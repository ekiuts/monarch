pragma Singleton

// BrightnessService.qml
// Two control paths, first match wins:
//
//   1. Laptop backlight: /sys/class/backlight entries, read via FileView,
//      written with brightnessctl (which uses logind, so it works for the
//      session user without extra setup).
//   2. Desktop monitors: DDC/CI over the display cable, via ddcutil
//      (VCP code 0x10 = brightness). The installer provides the
//      prerequisites — the ddcutil package, the i2c-dev module, and a
//      udev uaccess rule so the active seat user can reach /dev/i2c-*
//      without a group or re-login. Monitor OSDs sometimes ship with
//      DDC/CI disabled; it must be enabled there.
//
// The service is quiet when neither path exists: controlAvailable stays
// false, the bar widget hides, and the IPC status says so. This covers
// machines without ddcutil, without i2c access, and monitors that do not
// answer DDC.
//
// ddcutil talks raw i2c and is SLOW (a getvcp/setvcp round trip can take
// a second). Rules that follow from that:
//   - never poll: values are read on bootstrap, when the popup opens,
//     and after our own writes (which update the local value optimistically)
//   - writes are sparse: the popup slider applies on release, the IPC
//     steps apply once per call
//   - one write Process, restarted per write — ddcutil serializes on the
//     bus anyway

import QtQuick
import Quickshell
import Quickshell.Io
import qs

Singleton {
    id: root

    // ---- Public state ----

    // [{ kind: "ddc" | "backlight", id, name, value, max }]
    // id is the i2c bus number for ddc, the sysfs dir name for backlight.
    // value/max are raw; level below is the 0..100 convenience.
    property var displays: []

    readonly property bool controlAvailable: displays.length > 0

    // Primary display level 0..100, or -1 when nothing is controllable.
    readonly property int level: {
        if (displays.length === 0) return -1
        const d = displays[0]
        return d.max > 0 ? Math.round(d.value * 100 / d.max) : -1
    }

    // Forces instantiation from shell.qml. Singletons are lazy, and a
    // lazy brightness service is one that never detects anything.
    function bootstrap() {
        root._detect()
    }

    // ---- Public actions ----

    // Step every display by delta percent (clamped 0..100). Optimistic:
    // the local values update immediately; the writes follow async.
    function step(delta) {
        root._apply(v => Math.max(0, Math.min(100, v + delta)))
    }

    // Set every display to pct (0..100).
    function setLevel(pct) {
        const p = Math.max(0, Math.min(100, Math.round(pct)))
        root._apply(() => p)
    }

    // Set one display (by index into displays) to pct — the popup's
    // per-row slider. Optimistic update, enqueued write.
    function setDisplayLevel(index, pct) {
        if (index < 0 || index >= root.displays.length) return
        const d = root.displays[index]
        const p = Math.max(0, Math.min(100, Math.round(pct)))
        const newValue = Math.round(p * d.max / 100)
        const next = root.displays.slice()
        next[index] = Object.assign({}, d, { value: newValue })
        root.displays = next
        root._pendingWrites = root._pendingWrites.concat(
            [{ kind: d.kind, id: d.id, value: newValue, level: p }])
        if (!writeProc.running) root._runNextWrite()
    }

    // Re-read current values (popup open, diagnostics). Cheap for
    // backlight (FileView), slow-ish for DDC (one getvcp per display).
    function refresh() {
        if (root._backlightDir !== "") {
            backlightFile.reload()
            return
        }
        const list = root.displays
        for (let i = 0; i < list.length; i++) {
            if (list[i].kind === "ddc") root._readVcp(list[i].id)
        }
    }

    function statusText() {
        if (!root.controlAvailable) return "no brightness control"
        const out = []
        const list = root.displays
        for (let i = 0; i < list.length; i++) {
            const d = list[i]
            out.push(d.name + " "
                + Math.round(d.value * 100 / Math.max(1, d.max)) + "%")
        }
        return out.join(" | ")
    }

    // ---- Detection ----

    property string _backlightDir: ""    // first /sys/class/backlight entry

    function _detect() {
        // Backlight first: laptops, and it needs no external process.
        lsProc.command = ["ls", "-1", "/sys/class/backlight"]
        lsProc.running = true
        // If that finds nothing, the collector runs ddcutil detect
        // (see lsProc.onExited) — which finds nothing when ddcutil is
        // not installed, leaving the service quietly unavailable.
    }

    Process {
        id: lsProc
        stdout: StdioCollector {
            onStreamFinished: {
                const out = (this.text || "").trim()
                if (out.length > 0) {
                    const first = out.split("\n")[0].trim()
                    root._backlightDir = "/sys/class/backlight/" + first
                    backlightFile.path = root._backlightDir + "/brightness"
                    maxBacklightFile.path = root._backlightDir + "/max_brightness"
                    maxBacklightFile.reload()
                    backlightFile.reload()
                } else {
                    detectProc.running = true
                }
            }
        }
        stderr: SplitParser {
            splitMarker: "\n"
            onRead: line => console.warn("[Brightness] ls backlight:", line)
        }
    }

    // ---- Backlight path ----

    FileView {
        id: maxBacklightFile
        onTextChanged: root._backlightResync()
    }

    FileView {
        id: backlightFile
        onTextChanged: root._backlightResync()
    }

    function _backlightResync() {
        if (root._backlightDir === "") return
        const max = parseInt((maxBacklightFile.text() || "").trim())
        const cur = parseInt((backlightFile.text() || "").trim())
        if (!isFinite(max) || max <= 0 || !isFinite(cur)) return
        root.displays = [{
            kind: "backlight",
            id: root._backlightDir,
            name: "Backlight",
            value: cur,
            max: max,
        }]
    }

    // ---- DDC path ----

    // ddcutil detect parses to [{ id: bus, name }]; values are read
    // separately (getvcp 10 per bus).
    Process {
        id: detectProc
        command: ["ddcutil", "detect"]
        stdout: StdioCollector {
            onStreamFinished: {
                const text = this.text || ""
                const out = []
                const lines = text.split("\n")
                let bus = -1
                let mfg = ""
                let model = ""
                for (let i = 0; i < lines.length; i++) {
                    const line = lines[i].trim()
                    if (line.startsWith("Display ")) {
                        if (bus >= 0) out.push(root._ddcEntry(bus, mfg, model))
                        bus = -1
                        mfg = ""
                        model = ""
                    } else if (line.startsWith("I2C bus:")) {
                        const m = line.match(/i2c-(\d+)/)
                        if (m) bus = parseInt(m[1])
                    } else if (line.startsWith("Mfg id:")) {
                        mfg = line.slice(line.indexOf(":") + 1).trim()
                    } else if (line.startsWith("Model:")) {
                        model = line.slice(line.indexOf(":") + 1).trim()
                    }
                }
                if (bus >= 0) out.push(root._ddcEntry(bus, mfg, model))
                if (out.length === 0) return
                // Placeholder values; getvcp fills them in as it returns.
                root.displays = out
                for (let i = 0; i < out.length; i++) root._readVcp(out[i].id)
            }
        }
        stderr: SplitParser {
            splitMarker: "\n"
            onRead: line => console.warn("[Brightness] ddcutil detect:", line)
        }
        onExited: code => {
            // ddcutil missing, no /dev/i2c access, or no DDC-capable
            // display — all legitimately leave the service unavailable.
            if (code !== 0)
                console.log("[Brightness] DDC unavailable (ddcutil exit", code, ")")
        }
    }

    function _ddcEntry(bus, mfg, model) {
        // The model is the human name ("DELL S2721HGF"); the mfg line
        // ("DEL - Dell Inc.") adds nothing but length.
        return {
            kind: "ddc",
            id: bus,
            name: model || mfg || ("Display " + bus),
            value: 0,
            max: 100,
        }
    }

    // Read VCP 0x10 (brightness) for one bus. The collector matches the
    // bus, so overlapping reads (multi-display) land correctly.
    Process {
        id: getvcpProc
        stdout: StdioCollector {
            onStreamFinished: {
                const text = this.text || ""
                const m = text.match(/current value\s*=\s*(\d+),\s*max value\s*=\s*(\d+)/)
                if (!m) return
                const value = parseInt(m[1])
                const max = parseInt(m[2])
                const list = root.displays
                for (let i = 0; i < list.length; i++) {
                    if (list[i].kind === "ddc" && list[i].id === getvcpProc._bus) {
                        const next = list.slice()
                        next[i] = Object.assign({}, list[i], {
                            value: value,
                            max: max > 0 ? max : 100,
                        })
                        root.displays = next
                        break
                    }
                }
            }
        }
        property int _bus: -1
    }

    function _readVcp(bus) {
        getvcpProc._bus = bus
        getvcpProc.command = ["ddcutil", "getvcp", "10", "--bus", String(bus)]
        getvcpProc.running = false
        getvcpProc.running = true
    }

    // ---- Writes ----

    // Writes run one at a time: restarting a Process cancels the in-flight
    // run, so a queue serializes multi-display writes (and rapid steps
    // just replace the tail of the queue).
    property var _pendingWrites: []

    Process {
        id: writeProc
        onExited: root._runNextWrite()
        stderr: SplitParser {
            splitMarker: "\n"
            onRead: line => console.warn("[Brightness] write:", line)
        }
    }

    function _runNextWrite() {
        if (root._pendingWrites.length === 0) return
        const w = root._pendingWrites.shift()
        if (w.kind === "backlight") {
            writeProc.command = ["brightnessctl", "--class=backlight",
                "set", String(w.level) + "%"]
        } else {
            writeProc.command = ["ddcutil", "setvcp", "10",
                String(w.value), "--bus", String(w.id)]
        }
        writeProc.running = true
    }

    // Apply fn(levelPercent) -> newLevelPercent to every display, then
    // write. Optimistic local update so the bar and slider respond
    // instantly while ddcutil catches up.
    function _apply(fn) {
        if (!root.controlAvailable) return
        const list = root.displays
        const next = []
        const writes = []
        for (let i = 0; i < list.length; i++) {
            const d = list[i]
            const curLevel = Math.round(d.value * 100 / Math.max(1, d.max))
            const newLevel = fn(curLevel)
            const newValue = Math.round(newLevel * d.max / 100)
            next.push(Object.assign({}, d, { value: newValue }))
            writes.push({ kind: d.kind, id: d.id, value: newValue, level: newLevel })
        }
        root.displays = next
        root._pendingWrites = writes
        if (!writeProc.running) root._runNextWrite()
    }
}
