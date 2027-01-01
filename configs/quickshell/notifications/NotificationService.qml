pragma Singleton

// NotificationService.qml
//   - Monarch renders the persisted history in its own NotificationCenter.qml
//     popup opened from the bar bell (with a Do-not-disturb toggle and Clear all).
//     Popups remain mako-equivalent.
//   - Monarch additions for mako behavioural parity: the
//     x-canonical-private-synchronous hint replaces the
//     previous popup carrying the same key instead of stacking a new one,
//     the int:value hint drives a progress bar on the card, and the popup
//     stack is capped like mako's max-visible.
//
// Notification daemon + state for the popup stack. Replaces mako (and,
// upstream, swaync). Only one daemon can own org.freedesktop.Notifications
// at a time, so a running mako must be killed before this registers — the
// installer does that, and the niri config no longer spawns mako.
//
// Design:
//   - All received notifications are tracked; the trackedNotifications
//     model is the source of truth. The popup stack is rendered from
//     popupIds — only ids in that list get a floating card.
//   - Auto-expiring a popup just removes the id from popupIds; the
//     underlying Notification object stays tracked until it is dismissed.
//   - DND suppresses adding new notifications to popupIds (Critical
//     urgency bypasses this — Critical is meant to be unmissable).

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import qs

Singleton {
    id: root

    // ---- Public reactive state ----

    readonly property var trackedNotifications: server.trackedNotifications

    // Ids currently visible as floating popups.
    property var popupIds: []

    // mako parity: maximum simultaneously visible popups (mako's
    // max-visible). The oldest popup drops off the stack when exceeded;
    // it stays tracked.
    property int maxVisiblePopups: 5

    // Toggleable do-not-disturb. Doesn't persist across reloads (by
    // design). Surfaced by NotificationCenter.qml and mirrored by the bar
    // bell glyph while active.
    property bool dndEnabled: false

    // Map: notificationId -> Date.now() when it arrived.
    property var notificationTimestamps: ({})

    // Map: notificationId -> screen name where the popup should appear.
    // Set at receive time (= currentScreen at that moment) and never
    // changes, so a notification stays anchored to the monitor it spawned
    // on even when the user moves focus to another monitor.
    property var notificationScreens: ({})

    // Map: notificationId -> synchronous-replace key from the
    // x-canonical-private-synchronous hint (notify-send -h string:...).
    // A new notification with a key already recorded replaces the older
    // one — mako semantics.
    property var syncKeys: ({})

    // Map: notificationId -> int:value hint (0..100), rendered as a
    // progress bar on the card — mako semantics.
    property var progressValues: ({})

    // Bound externally (in shell.qml) to the currently focused output.
    // Used as the "spawn screen" for new notifications; falls back to the
    // first screen when empty.
    property string currentScreen: ""

    // Persisted notification history (oldest first, capped at historyLimit).
    // Each entry is a plain JSON object: ts, appName, appIcon, summary,
    // body, urgency ("low" | "normal" | "critical").
    property var history: []
    property int historyLimit: 200

    // Internal "tick" — incremented every minute so relativeTime() is
    // reactive.
    property int _tick: 0

    // History file load/save state.
    property bool _historyLoaded: false
    property var _pendingHistory: []

    // ---- Helpers ----

    function defaultActionFor(notif) {
        if (!notif || !notif.actions)
            return null;
        const list = notif.actions;
        for (let i = 0; i < list.length; i++) {
            if (list[i].identifier === "default")
                return list[i];
        }
        return null;
    }

    // Progress hint for a notification id, or -1 when it has none.
    function progressFor(id) {
        const v = root.progressValues[id];
        return v === undefined || v === null ? -1 : v;
    }

    // Resolve a notification image: pass URLs/paths through, look up bare
    // names via the icon theme.
    //
    // Quickshell hands us the hint pre-wrapped as `image://icon/<value>`
    // even when the value is a filesystem path — which is what a screenshot
    // tool sends. The icon provider cannot resolve a path, and rather than
    // failing it hands back a placeholder with status Ready: that is the
    // magenta/black checkerboard, and because the status is Ready no
    // load-failure check can filter it out.
    //
    // So unwrap those back to file:// URLs. Real files then render, and
    // missing ones produce a genuine Image.Error that the card collapses.
    function resolveImage(src) {
        if (!src)
            return "";

        const iconPrefix = "image://icon/";
        if (src.startsWith(iconPrefix)) {
            const inner = src.slice(iconPrefix.length);
            // Absolute path wrapped as an icon name — not an icon at all.
            if (inner.startsWith("/"))
                return "file://" + inner;
            return src;
        }

        if (src.startsWith("data:"))
            return src;
        if (src.startsWith("/"))
            return "file://" + src;
        if (src.indexOf("://") >= 0)
            return src;
        return Quickshell.iconPath(src, true);
    }

    // Relative-time string like "just now", "5 min ago", "3 hr ago", or a
    // date. relativeTime(id) works for live tracked notifications (via
    // notificationTimestamps); relativeTimeFor(ts) works for persisted
    // history entries, which only carry their timestamp.
    function relativeTimeFor(ts) {
        const _ = root._tick; // reactivity dependency
        if (!ts)
            return "";
        const diff = (Date.now() - ts) / 1000;
        if (diff < 60)
            return "just now";
        if (diff < 3600)
            return Math.floor(diff / 60) + " min ago";
        if (diff < 86400)
            return Math.floor(diff / 3600) + " hr ago";
        if (diff < 604800)
            return Math.floor(diff / 86400) + "d ago";
        return new Date(ts).toLocaleDateString();
    }

    function relativeTime(id) {
        const ts = root.notificationTimestamps[id];
        return ts ? root.relativeTimeFor(ts) : "";
    }

    // Auto-expire path — drops from popup stack but keeps in history.
    function removeFromPopup(id) {
        const next = root.popupIds.filter(x => x !== id);
        if (next.length !== root.popupIds.length)
            root.popupIds = next;
    }

    // Hard-dismiss every tracked notification (calls server CloseNotification).
    function clearAll() {
        const list = root.trackedNotifications.values.slice();
        for (let i = 0; i < list.length; i++) {
            if (list[i])
                list[i].dismiss();
        }
        root.popupIds = [];
    }

    // Clear persisted notification history (the live popup/tracked list is
    // controlled separately by clearAll()).
    function clearHistory() {
        root.history = [];
        root._pendingHistory = [];
        if (root._historyLoaded)
            root._saveHistory();
    }

    // Remove one persisted history entry by index (the notification center
    // passes the original history index, not the newest-first row index).
    function removeHistoryEntry(index) {
        if (index < 0 || index >= root.history.length)
            return;
        const next = root.history.slice();
        next.splice(index, 1);
        root.history = next;
        root._saveHistory();
    }

    // ---- Persisted history ----

    function _trimHistory(list) {
        const max = Math.max(0, root.historyLimit);
        if (max === 0)
            return [];
        if (list.length <= max)
            return list.slice();
        return list.slice(list.length - max);
    }

    function _saveHistory() {
        if (!root._historyLoaded)
            return;
        try {
            historyFile.setText(JSON.stringify(root.history));
        } catch (e) {
            console.warn("[NotificationService] history save error:", e);
        }
    }

    function _onHistoryLoaded(loaded) {
        const source = Array.isArray(loaded) ? loaded : [];
        const pending = (root._pendingHistory || []).slice();
        const merged = root._trimHistory(source.concat(pending));
        const changed = pending.length > 0 || merged.length !== source.length;
        root._pendingHistory = [];
        root._historyLoaded = true;
        root.history = merged;
        if (changed)
            root._saveHistory();
    }

    function _appendHistory(entry) {
        if (!root._historyLoaded) {
            const pending = (root._pendingHistory || []).slice();
            pending.push(entry);
            root._pendingHistory = pending;
            return;
        }
        const next = root.history.slice();
        next.push(entry);
        root.history = root._trimHistory(next);
        root._saveHistory();
    }

    function toggleDnd() {
        root.dndEnabled = !root.dndEnabled;
    }

    // ---- Internals ----

    NotificationServer {
        id: server

        bodySupported: true
        bodyMarkupSupported: true
        bodyHyperlinksSupported: true
        bodyImagesSupported: false
        imageSupported: true
        actionsSupported: true
        actionIconsSupported: false
        persistenceSupported: true        // we keep history
        inlineReplySupported: false

        keepOnReload: true

        onNotification: function (notif) {
            notif.tracked = true;

            // Monarch addition (mako parity): honour the hints notify-send
            // tools use. A volume helper, for example, sends
            //   string:x-canonical-private-synchronous:my-volume
            //   int:value:<0..100>
            // and expects the previous popup to be replaced, not stacked,
            // with a progress bar rendered.
            const hints = notif.hints || {};
            const syncKey = hints["x-canonical-private-synchronous"] || "";
            const rawValue = hints["value"];
            if (rawValue !== undefined && rawValue !== null) {
                const vals = Object.assign({}, root.progressValues);
                vals[notif.id] = Math.round(typeof rawValue === "number" ? rawValue : parseInt(rawValue, 10));
                root.progressValues = vals;
            }
            if (syncKey !== "") {
                // Dismiss every tracked notification carrying the same sync
                // key: the new one replaces it, exactly like mako. Search
                // by id string — object keys are always strings.
                const prevKeys = root.syncKeys;
                for (const pid in prevKeys) {
                    if (prevKeys[pid] !== syncKey)
                        continue;
                    const list = root.trackedNotifications.values;
                    for (let i = 0; i < list.length; i++) {
                        if (list[i] && String(list[i].id) === pid) {
                            list[i].dismiss();
                            break;
                        }
                    }
                }
                const keys = Object.assign({}, root.syncKeys);
                keys[notif.id] = syncKey;
                root.syncKeys = keys;
            }

            // Record timestamp
            const ts = Date.now();
            const stamps = Object.assign({}, root.notificationTimestamps);
            stamps[notif.id] = ts;
            root.notificationTimestamps = stamps;

            // Persist a compact, action-free snapshot of every notification
            // (criteria: content survives Quickshell restart; live actions
            // only make sense in the tracked Notification object).
            const urgency = notif.urgency === NotificationUrgency.Critical ? "critical" : (notif.urgency === NotificationUrgency.Low ? "low" : "normal");
            root._appendHistory({
                ts: ts,
                appName: notif.appName || "",
                appIcon: notif.appIcon || "",
                summary: notif.summary || "",
                body: notif.body || "",
                urgency: urgency
            });

            // Pin to the screen that's focused at the moment of arrival.
            // Fall back to the first screen if nothing is focused yet.
            const screens = Object.assign({}, root.notificationScreens);
            const fallback = Quickshell.screens.length > 0 ? Quickshell.screens[0].name : "";
            screens[notif.id] = root.currentScreen || fallback;
            root.notificationScreens = screens;

            // Decide if it should also pop. Critical bypasses DND.
            const isCritical = notif.urgency === NotificationUrgency.Critical;
            if (!root.dndEnabled || isCritical) {
                const ids = root.popupIds.slice();
                ids.push(notif.id);
                // mako parity: cap the visible stack (max-visible); the
                // oldest popup drops off but stays tracked.
                while (ids.length > root.maxVisiblePopups)
                    ids.shift();
                root.popupIds = ids;
            }
        }
    }

    // Cleanup popup ids, timestamps, sync keys and progress values when
    // notifications are removed (user dismissed / action invoked /
    // clearAll / sync-replace / app retracted).
    Connections {
        target: server.trackedNotifications
        function onObjectRemovedPost(obj, index) {
            if (!obj)
                return;
            const ids = root.popupIds.filter(x => x !== obj.id);
            if (ids.length !== root.popupIds.length)
                root.popupIds = ids;

            if (root.notificationTimestamps[obj.id] !== undefined) {
                const stamps = Object.assign({}, root.notificationTimestamps);
                delete stamps[obj.id];
                root.notificationTimestamps = stamps;
            }

            if (root.notificationScreens[obj.id] !== undefined) {
                const screens = Object.assign({}, root.notificationScreens);
                delete screens[obj.id];
                root.notificationScreens = screens;
            }

            if (root.syncKeys[obj.id] !== undefined) {
                const keys = Object.assign({}, root.syncKeys);
                delete keys[obj.id];
                root.syncKeys = keys;
            }

            if (root.progressValues[obj.id] !== undefined) {
                const vals = Object.assign({}, root.progressValues);
                delete vals[obj.id];
                root.progressValues = vals;
            }
        }
    }

    // Persisted history file. First run has no file: onLoadFailed starts
    // with an empty list; arriving notifications are queued in
    // _pendingHistory until the load settles.
    FileView {
        id: historyFile
        path: Quickshell.statePath("notification-history.json")
        watchChanges: false
        printErrors: false
        onLoaded: {
            let loaded = [];
            try {
                const data = JSON.parse(historyFile.text() || "[]");
                if (Array.isArray(data))
                    loaded = data;
            } catch (e) {
                console.warn("[NotificationService] history parse error:", e);
            }
            root._onHistoryLoaded(loaded);
        }
        onLoadFailed: function (err) {
            root._onHistoryLoaded([]);
        }
    }

    // 1-min tick driving reactive relative-time strings.
    Timer {
        interval: 60000
        repeat: true
        running: true
        onTriggered: root._tick++
    }
}
