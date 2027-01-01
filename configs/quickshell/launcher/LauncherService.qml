pragma Singleton

// LauncherService.qml
//   - the emoji mode (";" prefix) is not included; it needs a 413 KB dataset
//   - Local/config.jsonc overrides are not supported; the search engine is
//     hardcoded below (edit searchUrl/searchName to swap)
//   - Monarch's shell.qml closeModals() owns modal exclusion
// The calculator ("=") and web-search ("?") modes are kept: they are
// self-contained parts of how the service routes queries.
//
// App launcher state + frecency + multi-mode router. Replaces fuzzel.
//
// Modes (chosen by query prefix):
//   (default)  apps           — fuzzy substring on name+genericName+keywords
//   "="        calculator     — eval arithmetic; Enter copies result
//   "?"        web search     — Enter opens SEARCH_URL in default browser
//
// Public surface used by Launcher.qml + shell.qml IpcHandler:
//   popupOpen: bool
//   query: string
//   openPopup() / closePopup() / togglePopup()
//   openPopupWithQuery(prefix)            — opens with prefilled query
//   filtered: array<row>                  — see row schema below
//   launch(row)                           — switches on row.kind
//
// Row schemas:
//   { kind:"app",  entry:<DesktopEntry> }
//   { kind:"calc", text:"<formatted result>", query:"<original>" }
//   { kind:"web",  text:"<query without prefix>" }
//
// Frecency: one map keyed by desktop-entry id.
// Score = count * exp(-(now - lastUsed) / 30days_ms). Empty query: pure
// frecency desc, alphabetic tiebreak.

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // ---- Web-search engine ----
    //
    // To swap engines, change searchUrl + searchName. `%s` is replaced by
    // the URI-encoded query at search time. Some common alternatives:
    //
    //   DuckDuckGo:    "https://duckduckgo.com/?q=%s"           "DuckDuckGo"
    //   Google:        "https://www.google.com/search?q=%s"     "Google"
    //   Brave Search:  "https://search.brave.com/?q=%s"         "Brave Search"
    //   Kagi:          "https://kagi.com/?q=%s"                 "Kagi" (login)
    readonly property string searchUrl:  "https://duckduckgo.com/?q=%s"
    readonly property string searchName: "DuckDuckGo"

    // Terminal used for desktop entries with Terminal=true (htop, btop, ...).
    // Quickshell's DesktopEntry.execute() ignores runInTerminal, so those
    // commands would otherwise launch without a TTY and exit immediately.
    readonly property string terminal: "alacritty"

    // ---- Public state ----

    property bool popupOpen: false
    property string query: ""

    // Frecency map: { id -> {count, lastUsed} }.
    property var frecency: ({})

    // 30 days in ms — half-life-ish for the exponential decay.
    readonly property real _halfLifeMs: 30 * 24 * 60 * 60 * 1000

    // ---- Popup control ----

    function openPopup() {
        root.popupOpen = true
        root.query = ""
    }

    function openPopupWithQuery(prefix) {
        root.popupOpen = true
        root.query = prefix || ""
    }

    function closePopup() {
        root.popupOpen = false
    }

    function togglePopup() {
        if (root.popupOpen) closePopup()
        else                openPopup()
    }

    // ---- Frecency persistence ----

    FileView {
        id: frecencyFile
        path: Quickshell.statePath("launcher-frecency.json")
        watchChanges: false
        printErrors: true
        onLoaded: {
            try {
                const t = frecencyFile.text()
                root.frecency = (t && t.length > 0) ? JSON.parse(t) : ({})
            } catch (e) {
                console.warn("[LauncherService] frecency parse error:", e)
                root.frecency = ({})
            }
        }
        onLoadFailed: function(err) {
            // No existing file is the normal case on first run. Start empty.
            root.frecency = ({})
        }
    }

    // ---- Frecency helpers ----

    function _saveFrecency() {
        try {
            frecencyFile.setText(JSON.stringify(root.frecency))
        } catch (e) {
            console.warn("[LauncherService] frecency save error:", e)
        }
    }

    function _bump(key) {
        if (!key) return
        const m = root.frecency || {}
        const cur = m[key] || { count: 0, lastUsed: 0 }
        cur.count    = (cur.count || 0) + 1
        cur.lastUsed = Date.now()
        m[key] = cur
        root.frecency = m
        _saveFrecency()
    }

    function _scoreKey(key) {
        if (!key) return 0
        const r = root.frecency ? root.frecency[key] : null
        if (!r || !r.count) return 0
        const ageMs = Date.now() - (r.lastUsed || 0)
        return r.count * Math.exp(-ageMs / root._halfLifeMs)
    }

    function _scoreApp(entry) { return entry ? _scoreKey(entry.id) : 0 }

    // ---- App matching ----

    function _appHaystack(e) {
        let s = (e.name || "")
        if (e.genericName) s += " " + e.genericName
        if (e.keywords && e.keywords.length) s += " " + e.keywords.join(" ")
        return s.toLowerCase()
    }

    function _appMatches(entry, terms) {
        if (!terms.length) return true
        const h = _appHaystack(entry)
        for (let i = 0; i < terms.length; i++) {
            if (h.indexOf(terms[i]) < 0) return false
        }
        return true
    }

    function _filterApps(q) {
        const apps = DesktopEntries && DesktopEntries.applications
            ? DesktopEntries.applications.values
            : []
        const all = Array.isArray(apps) ? apps.slice() : Array.from(apps || [])
        const qq = (q || "").trim().toLowerCase()
        const terms = qq ? qq.split(/\s+/) : []
        const matched = qq
            ? all.filter(e => e && _appMatches(e, terms))
            : all
        // Force frecency to be a dependency by reading it.
        const _ = root.frecency
        matched.sort((a, b) => {
            const sa = _scoreApp(a), sb = _scoreApp(b)
            if (sa !== sb) return sb - sa
            return (a.name || "").localeCompare(b.name || "")
        })
        return matched.map(e => ({ kind: "app", entry: e, key: "app:" + e.id }))
    }

    // ---- Calculator ----
    //
    // Strict allowlist: only digits, basic operators, parens, decimal,
    // percent, and whitespace. No identifiers → no eval-injection surface
    // even though we use `Function()`. Returns a formatted string, or null
    // if invalid.

    readonly property var _calcAllow: /^[0-9+\-*/().,%\s]+$/

    function _evalCalc(expr) {
        if (!expr) return null
        const e = expr.trim().replace(/,/g, ".")   // accept European decimals
        if (!e.length) return null
        if (!_calcAllow.test(e)) return null
        let v
        try {
            // Wrap in parens so leading sign etc. parses as expression, not
            // statement.
            v = (new Function("return (" + e + ")"))()
        } catch (err) {
            return null
        }
        if (typeof v !== "number" || !isFinite(v)) return null
        return _formatNumber(v)
    }

    function _formatNumber(n) {
        if (Number.isInteger(n)) {
            return n.toString()
        }
        // Avoid scientific notation for "normal" numbers; switch when we
        // have to.
        const abs = Math.abs(n)
        if (abs !== 0 && (abs < 1e-6 || abs >= 1e15)) {
            return n.toExponential(6)
        }
        // Up to 10 significant figures, strip trailing zeros.
        let s = n.toPrecision(10)
        // Strip trailing zeros after a dot, then a dangling dot.
        if (s.indexOf(".") >= 0) {
            s = s.replace(/0+$/, "").replace(/\.$/, "")
        }
        return s
    }

    // ---- Mode router ----
    //
    // Every record carries a `key` that is unique within a single result
    // list, so the view can wrap `filtered` in a ScriptModel and diff it
    // (objectProp: "key") instead of rebuilding every delegate on each
    // keystroke. The modes are mutually exclusive, so keys only need to be
    // unique per kind: app ids are unique, and the web/calc modes return
    // at most one row each.

    readonly property var filtered: {
        const q = root.query || ""

        if (q.length > 0 && q.charAt(0) === "?") {
            const rest = q.slice(1)
            if (rest.length === 0) return []
            return [{ kind: "web", text: rest, key: "web" }]
        }

        if (q.length > 0 && q.charAt(0) === "=") {
            const result = _evalCalc(q.slice(1))
            return result !== null
                ? [{ kind: "calc", text: result, query: q, key: "calc" }]
                : []
        }

        return _filterApps(q)
    }

    // ---- Clipboard helper ----
    //
    // Use wl-copy (daemonizes, holds the selection regardless of which
    // surface is focused) instead of mutating Quickshell.clipboardText,
    // which on Wayland requires a focused qs window — we'd race against
    // the popup closing.

    function _setClipboard(text) {
        if (text === null || text === undefined) return
        try {
            Quickshell.execDetached(["wl-copy", "--", String(text)])
        } catch (e) {
            console.warn("[LauncherService] wl-copy failed:", e)
        }
    }

    // ---- Launch ----

    function _terminalCommand(entry) {
        const argv = [root.terminal]
        if (entry.workingDirectory)
            argv.push("--working-directory", entry.workingDirectory)
        argv.push("-e")
        return argv.concat(Array.from(entry.command || []))
    }

    function launch(row) {
        if (!row || !row.kind) return

        switch (row.kind) {
        case "app": {
            const entry = row.entry
            if (!entry) return
            _bump(entry.id)
            try {
                if (entry.runInTerminal) {
                    Quickshell.execDetached(root._terminalCommand(entry))
                } else {
                    entry.execute()
                }
            } catch (e) {
                console.warn("[LauncherService] entry launch failed:", e,
                    "— falling back to execDetached")
                try { if (entry.command) Quickshell.execDetached(entry.command) }
                catch (e2) { console.warn("[LauncherService] fallback also failed:", e2) }
            }
            break
        }
        case "calc": {
            _setClipboard(row.text)
            break
        }
        case "web": {
            const url = root.searchUrl.replace("%s", encodeURIComponent(row.text || ""))
            try { Quickshell.execDetached(["xdg-open", url]) }
            catch (e) { console.warn("[LauncherService] xdg-open failed:", e) }
            break
        }
        default:
            console.warn("[LauncherService] unknown row kind:", row.kind)
        }

        closePopup()
    }
}
