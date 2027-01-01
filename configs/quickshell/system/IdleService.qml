pragma Singleton

// IdleService.qml
//   - the timeouts are plain writable properties
//   - DPMS goes straight to niri's power-off-monitors / power-on-monitors
//     actions via niri msg (Monarch has no compositor abstraction layer;
//     the bar already talks to niri msg directly)
//   - the Caffeine Control Center tile is not included; the enabled switch
//     is surfaced by the power menu's Stay awake row, the bar's coffee
//     indicator and the idle IPC target
//
// Native idle handling. Replaces an external hypridle / swayidle daemon
// (Monarch previously shipped swayidle and removed it; this brings the
// function in-shell).
//
// Quickshell 0.3.0 exposes ext-idle-notifier-v1 as Quickshell.Wayland's
// IdleMonitor, so the shell can watch for user inactivity itself instead of
// having a second daemon watch and then poke us over IPC.
//
// Two stages, both independently disableable by setting their timeout to 0:
//
//   lockSeconds  - lock the session      default 300
//   dpmsSeconds  - blank the monitors    default 360
//
// Staging with ONE monitor
// ------------------------
// IdleMonitor carries a single timeout, so N stages would naively mean N
// monitors all racing the same activity stream. Instead we arm one monitor
// at the EARLIEST enabled timeout and express every later stage as a delay
// measured from that point:
//
//   lock 300, dpms 360  ->  monitor fires at 300
//                           lock  delay =   0  -> fire immediately
//                           dpms  delay =  60  -> Timer
//
// Any activity flips isIdle back to false, which cancels the pending delay
// timers and wakes the monitors if we were the one who blanked them.
//
// respectInhibitors
// -----------------
// Set true, so anything holding idle-inhibit-v1 (mpv, browsers playing
// video, Steam) suppresses the whole cycle for free.
//
// Not covered here
// ----------------
// Locking before suspend is SleepService's job (logind's PrepareForSleep
// via a delay inhibitor); see system/SleepService.qml.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.lock

Singleton {
    id: root

    // ---- Config ----
    //
    // Seconds of inactivity before each stage. 0 disables that stage.
    // Plain writable properties: a hot-reload edit or a test shell can
    // retune them without touching the file (the service re-arms itself
    // when they change).

    property int lockSeconds: 300
    property int dpmsSeconds: 360

    // ---- Public state ----

    // Master switch (the idle IPC target exposes it). Persisted nowhere on
    // purpose — a fresh shell starts awake.
    property bool enabled: true

    // True between the monitor firing and the next activity.
    readonly property bool idle: monitor.isIdle

    // True while we are the reason the monitors are off. Guards the wake
    // dispatch so activity doesn't spam a power-on at a compositor that was
    // never blanked by us. Also feeds LockService.screensBlanked (bound
    // from shell.qml), which makes the lock screen swallow blind keystrokes
    // typed at a dark screen.
    property bool monitorsBlanked: false

    // Apps currently asking us not to idle, over D-Bus. Strings of the form
    // "app: reason", published by system/inhibit-bridge.py.
    //
    // This is a separate channel from IdleMonitor's respectInhibitors, which
    // only covers the Wayland idle-inhibit-v1 protocol. Most browsers use
    // the older D-Bus route for windowed video — Firefox-family ones only
    // take a Wayland inhibitor when the video is fullscreen — so without
    // this a YouTube tab does not stop the lock.
    property var inhibitHolders: []
    readonly property bool externalInhibited: root.inhibitHolders.length > 0

    // ---- Derived scheduling ----

    readonly property var _stages: {
        const out = [];
        if (root.lockSeconds > 0)
            out.push(root.lockSeconds);
        if (root.dpmsSeconds > 0)
            out.push(root.dpmsSeconds);
        return out;
    }

    readonly property bool anyStageEnabled: _stages.length > 0

    // The point we arm the single IdleMonitor at.
    readonly property int firstStageSeconds: anyStageEnabled ? Math.min.apply(null, _stages) : 0

    // Each stage's offset from firstStageSeconds. -1 means "stage disabled".
    readonly property int lockDelayMs: lockSeconds > 0 ? (lockSeconds - firstStageSeconds) * 1000 : -1
    readonly property int dpmsDelayMs: dpmsSeconds > 0 ? (dpmsSeconds - firstStageSeconds) * 1000 : -1

    // ---- Public methods ----

    function setEnabled(on) {
        root.enabled = !!on;
    }
    function toggle() {
        root.enabled = !root.enabled;
    }

    // Force the DPMS stage now, without waiting for idle. Bound to the IPC
    // handler so a compositor keybind can blank the screen on demand.
    //
    // Arms wakeWatch, because otherwise this is a trap. The normal wake path
    // is the idle-to-active edge, and a manual blank never went idle, so
    // that edge never comes. niri does power the monitors back on on input,
    // but the wake watcher keeps that guarantee ours instead of the
    // compositor's, and costs nothing when it is already true.
    function blankNow() {
        root._manualBlank = true;
        root._wakeArmed = false;
        root._dpmsOff();
    }

    function statusText() {
        if (!root.enabled)
            return "idle handling disabled";
        if (!root.anyStageEnabled)
            return "no idle stages configured";
        if (root.externalInhibited) {
            // Lead with this: "why didn't my screen lock" is the question
            // this command exists to answer, and an app holding an inhibit
            // is the answer far more often than a misread timeout.
            return "inhibited by " + root.inhibitHolders.join(", ") + " | lock " + (root.lockSeconds > 0 ? root.lockSeconds + "s" : "off") + " | dpms " + (root.dpmsSeconds > 0 ? root.dpmsSeconds + "s" : "off");
        }
        return "armed at " + root.firstStageSeconds + "s" + " | lock " + (root.lockSeconds > 0 ? root.lockSeconds + "s" : "off") + " | dpms " + (root.dpmsSeconds > 0 ? root.dpmsSeconds + "s" : "off") + " | " + (root.idle ? "idle" : "active") + (root.monitorsBlanked ? " | monitors blanked" : "");
    }

    // ---- Internals ----

    // Set by bootstrap(). Gates the re-arm log so the binding system's first
    // evaluation of firstStageSeconds doesn't report itself as a re-arm.
    property bool _booted: false

    // True while the current blank came from blankNow() rather than from the
    // idle cycle. Only these need wakeWatch; an idle blank is already woken
    // by the main monitor's idle-to-active edge.
    property bool _manualBlank: false

    // wakeWatch has gone idle at least once, so the next active edge is real
    // input rather than the monitor initialising.
    property bool _wakeArmed: false

    // DPMS: niri exposes monitor power as config actions, so blank/wake is a
    // Process call — the same direct-niri-msg pattern the bar already uses
    // for workspace switching.
    Process {
        id: dpmsProc
        command: ["true"]
    }

    function _dpms(on) {
        dpmsProc.command = ["niri", "msg", "action", on ? "power-on-monitors" : "power-off-monitors"];
        dpmsProc.running = false;
        dpmsProc.running = true;
    }

    function _dpmsOff() {
        if (root.monitorsBlanked)
            return;
        root.monitorsBlanked = true;
        root._dpms(false);
    }

    function _dpmsOn() {
        root._manualBlank = false;
        root._wakeArmed = false;
        if (!root.monitorsBlanked)
            return;
        root.monitorsBlanked = false;
        root._dpms(true);
    }

    function _onIdle() {
        // Stage delays are measured from the monitor firing, so a 0 delay
        // means "this stage IS the monitor's timeout" — run it right now
        // rather than arming a zero-length Timer.
        if (root.lockDelayMs === 0)
            LockService.lock();
        else if (root.lockDelayMs > 0)
            lockTimer.restart();

        if (root.dpmsDelayMs === 0)
            root._dpmsOff();
        else if (root.dpmsDelayMs > 0)
            dpmsTimer.restart();
    }

    function _onActive() {
        lockTimer.stop();
        dpmsTimer.stop();
        root._dpmsOn();
        // Deliberately NOT unlocking. Waking the screen is not authentication;
        // LockService stays locked until PAM says otherwise.
    }

    IdleMonitor {
        id: monitor

        // Disarm entirely when disabled or when every stage is off. An
        // IdleMonitor with enabled=false holds no ext-idle-notifier
        // subscription at all, which is exactly the semantics we want.
        enabled: root.enabled && root.anyStageEnabled && !root.externalInhibited

        timeout: root.firstStageSeconds

        // Honour idle-inhibit-v1 holders: video players, presentation mode,
        // games. Covers the Wayland protocol only; the D-Bus half arrives
        // via externalInhibited above.
        respectInhibitors: true

        onIsIdleChanged: {
            if (monitor.isIdle)
                root._onIdle();
            else
                root._onActive();
        }
    }

    // Wake path for blankNow() only. Short timeout so it reaches the idle
    // state almost immediately after a manual blank; the next input then
    // produces the active edge that turns the monitors back on.
    //
    // respectInhibitors is deliberately false here, unlike the main monitor.
    // An inhibitor-respecting monitor never goes idle while a video plays,
    // which would leave _wakeArmed false and strand the screens dark — the
    // exact failure this exists to prevent.
    IdleMonitor {
        id: wakeWatch
        enabled: root.monitorsBlanked && root._manualBlank
        timeout: 1
        respectInhibitors: false
        onIsIdleChanged: {
            if (wakeWatch.isIdle) {
                root._wakeArmed = true;
                return;
            }
            // Ignore the false that comes from enabling/resetting; only a
            // transition after we've actually seen idle means real input.
            if (root._wakeArmed)
                root._dpmsOn();
        }
    }

    Timer {
        id: lockTimer
        interval: Math.max(0, root.lockDelayMs)
        repeat: false
        onTriggered: LockService.lock()
    }

    Timer {
        id: dpmsTimer
        interval: Math.max(0, root.dpmsDelayMs)
        repeat: false
        onTriggered: root._dpmsOff()
    }

    // Timeout edits land while we may be mid-cycle. Re-arming the monitor
    // with a new timeout does not re-run _onIdle, so drop any pending stage
    // timers and un-blank rather than leaving the user staring at a black
    // screen that no longer has a wake path.
    //
    // Two Quickshell IdleMonitor quirks combine here, both verified
    // empirically: the ext-idle-notification object keeps the timeout it
    // was created with (a runtime timeout change alone never re-subscribes),
    // and the timeout BINDING has not re-evaluated yet by the time this
    // change handler runs (the monitor still reads the old value here). So
    // a schedule change must push the new timeout imperatively, re-establish
    // the binding, and then cycle enabled — the false/true toggle destroys
    // and re-creates the notification with the fresh timeout. The enabled
    // binding is restored afterwards so every other edge (the enabled
    // switch, inhibit holders) stays declarative. Guarded on _booted so
    // the binding system's first evaluation during construction is left
    // alone.
    onFirstStageSecondsChanged: {
        lockTimer.stop();
        dpmsTimer.stop();
        root._dpmsOn();
        if (root._booted) {
            monitor.timeout = root.firstStageSeconds;
            monitor.timeout = Qt.binding(() => root.firstStageSeconds);
            monitor.enabled = false;
            monitor.enabled = Qt.binding(() => root.enabled && root.anyStageEnabled && !root.externalInhibited);
            console.log("[IdleService] re-armed:", root.statusText());
        }
    }

    onEnabledChanged: {
        if (!root.enabled) {
            lockTimer.stop();
            dpmsTimer.stop();
            root._dpmsOn();
        }
    }

    // ---- D-Bus inhibit bridge ----
    //
    // Quickshell can consume D-Bus services but cannot provide one, so the
    // ScreenSaver / PowerManagement.Inhibit names are owned by a helper
    // process that reports holder changes as JSON lines. See the file header
    // in system/inhibit-bridge.py for why both names and three object paths
    // are needed.

    property bool _wantBridge: false

    // Set when the helper exits 3 (PyGObject missing). Stops the death-watch
    // from spinning on a dependency that will not appear at runtime.
    property bool _bridgeUnavailable: false

    Process {
        id: inhibitBridge

        // pdeathsig: Quickshell does not reap children on exit, and this one
        // holds bus names. An orphan would keep owning
        // org.freedesktop.ScreenSaver after the shell died, so the next shell
        // silently fails to acquire it and every inhibit request is answered
        // by a corpse.
        command: ["setpriv", "--pdeathsig", "TERM", "--", "python3", Qt.resolvedUrl("inhibit-bridge.py").toString().replace("file://", "")]

        stdout: SplitParser {
            splitMarker: "\n"
            onRead: line => {
                if (!line || line.length === 0)
                    return;
                try {
                    const payload = JSON.parse(line);
                    root.inhibitHolders = payload.holders || [];
                } catch (e) {
                    console.warn("[IdleService] inhibit bridge parse error:", e, "line:", line);
                }
            }
        }
        stderr: SplitParser {
            splitMarker: "\n"
            onRead: line => console.warn("[IdleService inhibit-bridge]", line)
        }

        onExited: code => {
            if (code === 3) {
                root._bridgeUnavailable = true;
                console.warn("[IdleService] D-Bus idle inhibits unavailable " + "(python-gobject missing); Wayland inhibits still honoured");
            }
        }
        onRunningChanged: {
            if (running)
                return;
            // Anything we were told about died with the helper; holding stale
            // holders would inhibit idle forever.
            root.inhibitHolders = [];
            if (root._wantBridge && !root._bridgeUnavailable) {
                console.warn("[IdleService] inhibit bridge exited, restarting...");
                running = true;
            }
        }
    }

    // Forces instantiation from shell.qml. Singletons are lazy, and a lazy
    // idle service is one that never arms.
    function bootstrap() {
        root._booted = true;
        root._wantBridge = true;
        inhibitBridge.running = true;
        console.log("[IdleService] initial:", root.statusText());
    }
}
