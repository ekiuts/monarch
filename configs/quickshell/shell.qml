// Monarch Quickshell bar (glass theme) for niri.
// Reload after editing: systemctl --user restart quickshell.service
// Quickshell also live-reloads this file when it changes. The pragmas below
// are the exception: UseQApplication only takes effect on a full restart.
// It is required for tray icon menus (SystemTrayItem.display() renders a
// platform QMenu, which needs QApplication instead of QGuiApplication).
//@ pragma UseQApplication
//@ pragma IconTheme Adwaita
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower
import Quickshell.Bluetooth
import qs                  // root singletons (Theme, Glyphs)
import qs.lock              // in-shell screen lock (Lock + LockService)
import qs.system            // in-shell idle + suspend locking (IdleService, SleepService)
import qs.notifications     // in-shell notification daemon (NotificationService, NotificationCard)
import qs.polkit            // in-shell polkit agent (PolkitService, PolkitDialog)
import qs.network           // in-shell network state + picker (NetworkService, NetworkPopup)
import qs.bluetooth         // in-shell bluetooth picker (BluetoothPopup)
import qs.brightness        // in-shell brightness (BrightnessService, BrightnessPopup)
import qs.audio             // in-shell audio output picker (AudioService, AudioPopup)
import qs.launcher          // in-shell app launcher (LauncherService, Launcher)
import qs.clipboard         // in-shell clipboard history (ClipboardService, ClipboardPopup)
import qs.wallpaper         // in-shell wallpaper service + picker (WallpaperService, WallpaperPopup)
import qs.calendar          // in-shell month calendar popup (CalendarPopup)

Scope {
    id: root

    // --- Theme (glass) -------------------------------------------------------
    property color glassBg: Qt.rgba(0.10, 0.12, 0.16, 0.38)
    property color glassBorder: Qt.rgba(1, 1, 1, 0.18)
    property color glassBorderHi: Qt.rgba(1, 1, 1, 0.35)
    property color textMain: "#e8edf5"
    property color textDim: Qt.rgba(0.91, 0.93, 0.96, 0.60)
    property color accent: "#8bd5ff"
    property color accentWarm: "#f5c177"
    property color accentGood: "#a6e3a1"
    property color accentBad: "#ff7070"
    property string fontFamily: "JetBrainsMono Nerd Font"
    property int fontSize: 12

    // --- System state --------------------------------------------------------
    property int cpuUsage: 0
    property int memUsage: 0
    property double lastCpuIdle: 0
    property double lastCpuTotal: 0
    property var workspaces: []
    property string activeWindow: ""

    // Battery from UPower's aggregate DisplayDevice (D-Bus reactive).
    // Hidden on desktops and systems without a laptop battery.
    readonly property var battery: UPower.displayDevice
    readonly property bool batteryVisible: {
        const d = UPower.displayDevice;
        return !!(d && d.ready && d.isLaptopBattery && d.percentage >= 0);
    }
    readonly property bool batteryCharging: batteryVisible
        && (battery.state === UPowerDeviceState.Charging
            || battery.state === UPowerDeviceState.PendingCharge)
    readonly property int batteryPercent: root.battery
        ? Math.round(root.battery.percentage) : 0

    // Focused output, derived from the workspace poll below (the focused
    // workspace carries its output). Used to anchor new notification popups
    // and keyboard-open modals (Mod+P wallpaper, Mod+D launcher, Mod+V
    // clipboard, polkit) to the focused monitor. Before the first poll lands
    // (or if the poll fails) fall back to the first screen instead of an
    // empty string, so those modals still have a monitor to open on.
    readonly property string focusedOutput: {
        for (let i = 0; i < root.workspaces.length; i++) {
            if (root.workspaces[i].is_focused && root.workspaces[i].output)
                return root.workspaces[i].output;
        }
        if (Quickshell.screens && Quickshell.screens.length > 0)
            return Quickshell.screens[0].name;
        return "";
    }

    // Default audio sink (shown in the bar; managed by PipeWire/WirePlumber)
    // and default source (microphone). Both are writable through
    // Quickshell's Pipewire objects, which is how the volume/mic IPC
    // handlers and the bar's own controls drive them natively.
    readonly property var audioSink: Pipewire.defaultAudioSink
    readonly property bool hasAudioSink: audioSink !== null && audioSink !== undefined
    readonly property var audioSource: Pipewire.defaultAudioSource
    readonly property bool hasAudioSource: audioSource !== null && audioSource !== undefined
    // Quickshell lists every registered StatusNotifierItem regardless of its
    // Status. AppIndicator-style smart trays (udiskie --smart-tray) keep the
    // item registered and mark it Passive when no device is handled, so filter
    // Passive items out ourselves.
    readonly property var visibleTrayItems: SystemTray.items.values.filter(item =>
        item && item.status !== Status.Passive)
    readonly property bool hasTrayItems: visibleTrayItems.length > 0
    readonly property bool hasStatusItems: hasAudioSink || hasTrayItems
    readonly property int volumePercent: hasAudioSink && audioSink.audio ? Math.round(audioSink.audio.volume * 100) : 0
    readonly property bool muted: hasAudioSink && audioSink.audio ? audioSink.audio.muted : false
    readonly property bool micMuted: hasAudioSource && audioSource.audio ? audioSource.audio.muted : false

    PwObjectTracker {
        objects: {
            const objs = [];
            if (root.audioSink)
                objs.push(root.audioSink);
            if (root.audioSource)
                objs.push(root.audioSource);
            return objs;
        }
    }

    // --- Power profile indicator ----------------------------------------------
    // Native PowerProfiles (power-profiles-daemon over D-Bus, reactive — no
    // polling); clicking cycles power-saver -> balanced -> performance, or
    // power-saver -> balanced when the system has no performance profile.
    function powerProfileName() {
        if (PowerProfiles.profile === PowerProfile.PowerSaver)
            return "power-saver";
        if (PowerProfiles.profile === PowerProfile.Performance)
            return "performance";
        return "balanced";
    }

    function powerProfileGlyph() {
        if (PowerProfiles.profile === PowerProfile.PowerSaver)
            return Glyphs.powerSaver;
        if (PowerProfiles.profile === PowerProfile.Performance)
            return Glyphs.powerPerformance;
        return Glyphs.powerBalanced;
    }

    function powerProfileColor() {
        if (PowerProfiles.profile === PowerProfile.PowerSaver)
            return root.accentGood;
        if (PowerProfiles.profile === PowerProfile.Performance)
            return root.accentWarm;
        return root.accent;
    }

    function cyclePowerProfile() {
        if (PowerProfiles.profile === PowerProfile.PowerSaver) {
            PowerProfiles.profile = PowerProfile.Balanced;
        } else if (PowerProfiles.profile === PowerProfile.Balanced) {
            PowerProfiles.profile = PowerProfiles.hasPerformanceProfile
                ? PowerProfile.Performance : PowerProfile.PowerSaver;
        } else {
            PowerProfiles.profile = PowerProfile.PowerSaver;
        }
    }

    // --- Battery indicator ----------------------------------------------------
    function batteryGlyph() {
        if (root.batteryCharging)
            return Glyphs.batteryCharging;
        if (!root.batteryVisible)
            return Glyphs.batteryFull;
        const pct = root.battery.percentage;
        if (pct <= 15)
            return Glyphs.batteryAlert;
        if (pct < 30)
            return Glyphs.batteryLow;
        if (pct < 60)
            return Glyphs.batteryMedium;
        if (pct < 80)
            return Glyphs.batteryHigh;
        return Glyphs.batteryFull;
    }

    function batteryColor() {
        if (!root.batteryVisible)
            return root.textDim;
        if (root.batteryCharging)
            return root.accent;
        if (root.battery.percentage <= 10)
            return root.accentBad;
        if (root.battery.percentage <= 20)
            return root.accentWarm;
        return root.accentGood;
    }

    // Native volume control: the bar widget (wheel, right click), the XF86
    // audio keys and the volume IPC target all go through these, so there
    // is exactly one implementation. The widget itself is the live
    // feedback (icon + percentage on every change, from any source); left
    // click opens the audio output picker, which has its own volume slider.
    // Volume is clamped at 100%.
    function stepVolume(delta) {
        if (!root.hasAudioSink || !root.audioSink.audio)
            return;
        root.audioSink.audio.volume = Math.max(0, Math.min(1, root.audioSink.audio.volume + delta));
    }

    function toggleMute() {
        if (root.hasAudioSink && root.audioSink.audio)
            root.audioSink.audio.muted = !root.audioSink.audio.muted;
    }

    function volumeGlyph() {
        if (!root.hasAudioSink || root.muted || root.volumePercent <= 0)
            return Glyphs.volumeOff;
        if (root.volumePercent < 34)
            return Glyphs.volumeLow;
        if (root.volumePercent < 67)
            return Glyphs.volumeMedium;
        return Glyphs.volumeHigh;
    }

    // --- Power menu (Fuzzel palette) -----------------------------------------
    // Fuzzel colors use RGBA; Qt.rgba keeps the conversion explicit.
    readonly property color fuzzelBackground: Qt.rgba(0x1a / 255, 0x20 / 255, 0x2b / 255, 0xe6 / 255)
    readonly property color fuzzelSelection: Qt.rgba(0x8b / 255, 0xd5 / 255, 1.0, 0x33 / 255)
    readonly property color fuzzelBorder: Qt.rgba(1, 1, 1, 0x40 / 255)

    property bool powerMenuOpen: false
    property string powerMenuScreen: ""
    property int powerMenuIndex: 0
    readonly property var powerActions: [
        {
            label: "Lock",
            icon: Glyphs.lock,
            action: "lock"
        },
        {
            label: "Stay awake",
            icon: Glyphs.coffee,
            action: "toggleIdle",
            status: IdleService.enabled ? "" : "on"
        },
        {
            label: "Log out",
            icon: Glyphs.logout,
            command: ["niri", "msg", "action", "quit"]
        },
        {
            label: "Suspend",
            icon: Glyphs.suspend,
            command: ["systemctl", "suspend"]
        },
        {
            label: "Reboot",
            icon: Glyphs.reboot,
            command: ["systemctl", "reboot"]
        },
        {
            label: "Shutdown",
            icon: Glyphs.shutdown,
            command: ["systemctl", "poweroff"]
        }
    ]

    // One modal at a time across the power menu,
    // the pickers and the launcher.
    function closeModals() {
        root.hideTooltip();
        root.powerMenuOpen = false;
        root.networkPickerOpen = false;
        root.bluetoothPickerOpen = false;
        root.brightnessPickerOpen = false;
        root.audioPickerOpen = false;
        root.wallpaperPickerOpen = false;
        root.calendarOpen = false;
        root.notificationCenterOpen = false;
        LauncherService.closePopup();
        ClipboardService.closePopup();
    }

    function openPowerMenu(screenName) {
        root.closeModals();
        root.powerMenuScreen = screenName;
        root.powerMenuIndex = 0;
        root.powerMenuOpen = true;
    }

    function closePowerMenu() {
        root.powerMenuOpen = false;
    }

    function movePowerSelection(delta) {
        var count = root.powerActions.length;
        if (count === 0)
            return;
        root.powerMenuIndex = (root.powerMenuIndex + delta + count) % count;
    }

    function runPowerAction(index) {
        if (index < 0 || index >= root.powerActions.length)
            return;
        var item = root.powerActions[index];
        root.powerMenuOpen = false;
        if (item.action === "lock") {
            LockService.lock();
        } else if (item.action === "toggleIdle") {
            IdleService.toggle();
        } else if (item.command) {
            Quickshell.execDetached(item.command);
        }
    }

    function runPowerSelection() {
        root.runPowerAction(root.powerMenuIndex);
    }

    // Clock
    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    // --- Calendar popup (power-menu pattern) --------------------------------
    // Opened by clicking the bar's date/time widget; one modal at a time.
    property bool calendarOpen: false
    property string calendarScreen: ""

    function openCalendar(screenName) {
        root.closeModals();
        root.calendarScreen = screenName;
        root.calendarOpen = true;
    }

    function closeCalendar() {
        root.calendarOpen = false;
    }

    // --- Notification center (power-menu pattern) ---------------------------
    // Opened by clicking the bar bell; shows persisted history with a DND
    // toggle and Clear all. One modal at a time.
    property bool notificationCenterOpen: false
    property string notificationCenterScreen: ""

    function openNotificationCenter(screenName) {
        root.closeModals();
        root.notificationCenterScreen = screenName;
        root.notificationCenterOpen = true;
    }

    function closeNotificationCenter() {
        root.notificationCenterOpen = false;
    }

    // --- Network picker (power-menu pattern) ------------------------------
    // One modal at a time with the power menu; open on the screen whose bar
    // widget was clicked.
    property bool networkPickerOpen: false
    property string networkPickerScreen: ""

    // The active Wi-Fi row from the same reactive list the picker shows;
    // null when not connected (wired or offline).
    readonly property var currentWifi: {
        const nets = NetworkService.wirelessNetworks;
        for (let i = 0; i < nets.length; i++)
            if (nets[i].inUse)
                return nets[i];
        return null;
    }

    function signalBars(pct) {
        if (pct >= 75)
            return "▂▄▆█";
        if (pct >= 50)
            return "▂▄▆";
        if (pct >= 25)
            return "▂▄";
        return "▂";
    }

    // Nerd Font glyph substitutions for known tray applets: their theme
    // icons look foreign next to the bar's glyph set, so matched applets
    // render as glyphs instead. Keyed on the StatusNotifierItem id and
    // title (udiskie reports both as "udiskie").
    function trayGlyph(item) {
        if (!item)
            return "";
        const key = ((item.id || "") + " " + (item.title || "")).toLowerCase();
        if (key.indexOf("udiskie") >= 0)
            return Glyphs.usbDrive;
        return "";
    }

    // Tint for the substituted glyphs (udiskie gets the status accent instead
    // of the default white text colour).
    function trayGlyphColor(item) {
        if (!item)
            return root.textMain;
        const key = ((item.id || "") + " " + (item.title || "")).toLowerCase();
        if (key.indexOf("udiskie") >= 0)
            return root.accent;
        return root.textMain;
    }

    // --- Shared tooltip ------------------------------------------------------
    // One click-through overlay per screen (declared below the bar) shows this
    // state. Bar widgets call root.showTooltip(text, screenName, item) on
    // hover; tooltipX is the anchor center in screen coordinates, and
    // tooltipY sits just below the hovered widget. A short delay avoids
    // flicker while sweeping across the bar.
    property string tooltipText: ""
    property string tooltipScreen: ""
    property real tooltipX: 0
    property real tooltipY: 0
    property string _pendingTooltipText: ""

    Timer {
        id: tooltipDelay
        interval: 300
        repeat: false
        onTriggered: root.tooltipText = root._pendingTooltipText
    }

    function showTooltip(text, screenName, item) {
        if (!text || !item) {
            root.hideTooltip();
            return;
        }
        const p = item.mapToItem(null, item.width / 2, item.height);
        root._pendingTooltipText = String(text);
        root.tooltipScreen = screenName;
        root.tooltipX = p.x;
        root.tooltipY = p.y + 6;
        tooltipDelay.restart();
    }

    function hideTooltip() {
        tooltipDelay.stop();
        root._pendingTooltipText = "";
        root.tooltipText = "";
    }

    function powerProfileTooltip() {
        return "Power profile: " + root.powerProfileName() + " — click to cycle";
    }

    function batteryTooltip() {
        if (!root.batteryVisible)
            return "";
        return "Battery: " + root.batteryPercent + "% ("
            + UPowerDeviceState.toString(root.battery.state).toLowerCase() + ")";
    }

    function volumeTooltip() {
        if (!root.hasAudioSink)
            return "";
        const level = root.muted ? "Muted" : root.volumePercent + "%";
        const name = AudioService.displayName(root.audioSink);
        return level + (name ? " — " + name : "") + " · click for outputs";
    }

    function networkTooltip() {
        if (root.currentWifi !== null) {
            const ssid = NetworkService.currentSsid || "Wi-Fi";
            return ssid + " · " + root.currentWifi.signal + "% — click to manage";
        }
        if (NetworkService.wiredConnected)
            return "Wired connection — click to manage";
        return "Network: " + NetworkService.globalState + " — click to manage";
    }

    function bluetoothTooltip() {
        const adapter = Bluetooth.defaultAdapter;
        if (!adapter)
            return "";
        if (!adapter.enabled)
            return "Bluetooth off — click to manage";
        const devices = Bluetooth.devices.values;
        const names = [];
        for (let i = 0; i < devices.length; i++) {
            const device = devices[i];
            if (device && device.connected)
                names.push(device.name || device.deviceName || device.address || "device");
        }
        return names.length > 0
            ? "Bluetooth: " + names.join(", ") + " — click to manage"
            : "Bluetooth on — click to manage";
    }

    function brightnessTooltip() {
        return "Brightness: " + BrightnessService.level + "% — click to adjust";
    }

    function trayTooltip(item) {
        if (!item)
            return "";
        const title = item.tooltipTitle || item.title || item.id || "System tray";
        const desc = item.tooltipDescription || "";
        let text = desc ? title + " — " + desc : title;
        if (!desc) {
            const key = ((item.id || "") + " " + (item.title || "")).toLowerCase();
            if (key.indexOf("udiskie") >= 0)
                text = "Removable media (udiskie)";
        }
        if (item.hasMenu)
            text += " · click for menu";
        return text;
    }

    function openNetworkPicker(screenName) {
        root.closeModals();
        root.networkPickerScreen = screenName;
        root.networkPickerOpen = true;
    }

    function closeNetworkPicker() {
        root.networkPickerOpen = false;
    }

    // --- Bluetooth picker (same pattern) ------------------------------------
    property bool bluetoothPickerOpen: false
    property string bluetoothPickerScreen: ""

    // True when any Bluetooth device is connected (bar widget state).
    readonly property bool bluetoothConnected: Bluetooth.devices.values.some(d => d && d.connected)

    function openBluetoothPicker(screenName) {
        root.closeModals();
        root.bluetoothPickerScreen = screenName;
        root.bluetoothPickerOpen = true;
    }

    function closeBluetoothPicker() {
        root.bluetoothPickerOpen = false;
    }

    // --- Brightness picker (same pattern) -------------------------------------
    property bool brightnessPickerOpen: false
    property string brightnessPickerScreen: ""

    function openBrightnessPicker(screenName) {
        root.closeModals();
        root.brightnessPickerScreen = screenName;
        root.brightnessPickerOpen = true;
    }

    function closeBrightnessPicker() {
        root.brightnessPickerOpen = false;
    }

    // --- Audio output picker (same pattern) -----------------------------------
    property bool audioPickerOpen: false
    property string audioPickerScreen: ""

    function openAudioPicker(screenName) {
        root.closeModals();
        root.audioPickerScreen = screenName;
        root.audioPickerOpen = true;
    }

    function closeAudioPicker() {
        root.audioPickerOpen = false;
    }

    // --- Wallpaper picker (same pattern) ---------------------------------------
    property bool wallpaperPickerOpen: false
    property string wallpaperPickerScreen: ""

    function openWallpaperPicker(screenName) {
        root.closeModals();
        root.wallpaperPickerScreen = screenName;
        root.wallpaperPickerOpen = true;
    }

    function closeWallpaperPicker() {
        root.wallpaperPickerOpen = false;
    }

    function updateCpu(text) {
        if (!text)
            return;
        var p = text.split("\n")[0].trim().split(/\s+/);
        if (p[0] !== "cpu")
            return;
        var idle = parseInt(p[4]) + parseInt(p[5]);
        // /proc/stat: cpu user nice system idle iowait irq softirq steal
        // guest guest_nice. guest/guest_nice are already included in
        // user/nice, so only sum fields 1..8 to avoid double counting.
        var total = 0;
        for (var i = 1; i <= 8 && i < p.length; i++)
            total += parseInt(p[i]);
        if (root.lastCpuTotal > 0) {
            var totalDiff = total - root.lastCpuTotal;
            var idleDiff = idle - root.lastCpuIdle;
            if (totalDiff > 0)
                root.cpuUsage = Math.round(100 * (totalDiff - idleDiff) / totalDiff);
        }
        root.lastCpuTotal = total;
        root.lastCpuIdle = idle;
    }

    function updateMemory(text) {
        var total = 0;
        var avail = 0;
        var lines = (text || "").split("\n");
        for (var i = 0; i < lines.length; i++) {
            var line = lines[i];
            if (line.indexOf("MemTotal:") === 0)
                total = parseInt(line.match(/\d+/)[0]);
            else if (line.indexOf("MemAvailable:") === 0)
                avail = parseInt(line.match(/\d+/)[0]);
        }
        if (total > 0)
            root.memUsage = Math.round(100 * (total - avail) / total);
    }

    // CPU and memory polling: read /proc directly with FileView (no shell
    // process per poll). The Timer below calls reload() every 2 seconds.
    FileView {
        id: statFile
        path: "/proc/stat"
        onTextChanged: root.updateCpu(statFile.text())
    }

    FileView {
        id: memFile
        path: "/proc/meminfo"
        onTextChanged: root.updateMemory(memFile.text())
    }

    // Niri workspaces (JSON)
    Process {
        id: wsProc
        command: ["niri", "msg", "-j", "workspaces"]
        stdout: StdioCollector {
            id: wsOut
            onStreamFinished: {
                try {
                    var ws = JSON.parse(wsOut.text || "[]");
                    ws.sort((a, b) => {
                        if (a.output !== b.output)
                            return (a.output || "").localeCompare(b.output || "");
                        return a.idx - b.idx;
                    });
                    root.workspaces = ws;
                } catch (e) {
                    root.workspaces = [];
                }
            }
        }
    }

    // Focused window title (JSON)
    Process {
        id: winProc
        command: ["niri", "msg", "-j", "focused-window"]
        stdout: StdioCollector {
            id: winOut
            onStreamFinished: {
                try {
                    var win = JSON.parse(winOut.text || "null");
                    root.activeWindow = (win && win.title) ? win.title : "";
                } catch (e) {
                    root.activeWindow = "";
                }
            }
        }
    }

    function poll() {
        statFile.reload();
        memFile.reload();
        wsProc.running = false;
        wsProc.running = true;
        winProc.running = false;
        winProc.running = true;
    }

    Timer {
        interval: 2000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.poll()
    }

    // --- Bar per screen ------------------------------------------------------
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: bar
            required property var modelData
            screen: modelData

            anchors {
                top: true
                left: true
                right: true
            }

            implicitHeight: 48
            color: "transparent"

            // Floating glass pill
            Rectangle {
                id: pill
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                anchors.topMargin: 6
                anchors.bottomMargin: 4
                radius: 16
                color: root.glassBg
                border.width: 1
                border.color: root.glassBorder

                // subtle top highlight for "glass" feel
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    height: 1
                    color: root.glassBorderHi
                    opacity: 0.6
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 12

                    // Applications launcher — monarch logo
                    Rectangle {
                        id: appsButton
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        radius: 8
                        color: appsMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : "transparent"

                        Text {
                            anchors.centerIn: parent
                            text: Glyphs.launcher
                            color: root.accent
                            font.pixelSize: 16
                            font.family: root.fontFamily
                        }

                        MouseArea {
                            id: appsMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onEntered: root.showTooltip("Application launcher", bar.screen.name, appsButton)
                            onExited: root.hideTooltip()
                            onPressed: root.hideTooltip()
                            onClicked: {
                                root.closeModals();
                                LauncherService.openPopup();
                            }
                        }
                    }

                    Rectangle {
                        width: 1
                        height: 16
                        color: root.glassBorder
                    }

                    // CPU
                    Row {
                        spacing: 6
                        Text {
                            text: Glyphs.cpu
                            color: root.accentWarm
                            font.pixelSize: root.fontSize
                            font.family: root.fontFamily
                        }
                        Text {
                            text: root.cpuUsage + "%"
                            color: root.textMain
                            font.pixelSize: root.fontSize
                            font.family: root.fontFamily
                        }
                    }

                    // Memory (same diagnostics group as CPU; no divider between them)
                    Row {
                        spacing: 6
                        Text {
                            text: Glyphs.memory
                            color: root.accentGood
                            font.pixelSize: root.fontSize
                            font.family: root.fontFamily
                        }
                        Text {
                            text: root.memUsage + "%"
                            color: root.textMain
                            font.pixelSize: root.fontSize
                            font.family: root.fontFamily
                        }
                    }

                    // Power profile indicator (power-profiles-daemon, native
                    // PowerProfiles over D-Bus): leaf = power-saver, gauge =
                    // balanced, speedometer = performance. Click cycles.
                    Rectangle {
                        id: powerProfileControl
                        Layout.preferredWidth: powerProfileGlyph.implicitWidth + 12
                        Layout.preferredHeight: 30
                        radius: 8
                        color: powerProfileMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : "transparent"

                        Text {
                            id: powerProfileGlyph
                            anchors.centerIn: parent
                            text: root.powerProfileGlyph()
                            color: root.powerProfileColor()
                            font.pixelSize: root.fontSize + 1
                            font.family: root.fontFamily
                        }

                        MouseArea {
                            id: powerProfileMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.showTooltip(root.powerProfileTooltip(), bar.screen.name, powerProfileControl)
                            onExited: root.hideTooltip()
                            onPressed: root.hideTooltip()
                            onClicked: root.cyclePowerProfile()
                        }
                    }

                    Rectangle {
                        width: 1
                        height: 16
                        color: root.glassBorder
                    }

                    // Workspaces (niri)
                    Row {
                        spacing: 6
                        Repeater {
                            model: root.workspaces.filter(ws => !ws.output || ws.output === bar.screen.name)
                            delegate: Rectangle {
                                id: wsPill
                                required property var modelData
                                readonly property bool focused: modelData.is_focused
                                readonly property bool active: modelData.is_active
                                readonly property bool hasWindow: (modelData.active_window_id !== null && modelData.active_window_id !== undefined)
                                width: focused ? 30 : 24
                                height: 24
                                radius: 8
                                color: focused ? Qt.rgba(0.55, 0.84, 1.0, 0.28) : (active ? Qt.rgba(1, 1, 1, 0.10) : "transparent")
                                border.width: (focused || active) ? 1 : 0
                                border.color: focused ? Qt.rgba(0.55, 0.84, 1.0, 0.55) : root.glassBorder

                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.idx
                                    color: focused ? root.accent : (hasWindow ? root.textMain : root.textDim)
                                    font.pixelSize: root.fontSize - 1
                                    font.family: root.fontFamily
                                    font.bold: focused
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onEntered: root.showTooltip("Switch to workspace " + modelData.idx, bar.screen.name, wsPill)
                                    onExited: root.hideTooltip()
                                    onPressed: root.hideTooltip()
                                    onClicked: {
                                        wsSwitch.command = ["niri", "msg", "action", "focus-workspace", String(modelData.idx)];
                                        wsSwitch.running = false;
                                        wsSwitch.running = true;
                                    }
                                }
                            }
                        }
                    }

                    // Active window title
                    // Uncomment below to include in bar
                    // Text {
                    //     Layout.fillWidth: true
                    //     Layout.maximumWidth: 500
                    //     text: root.activeWindow
                    //     color: root.textDim
                    //     font.pixelSize: root.fontSize - 1
                    //     font.family: root.fontFamily
                    //     elide: Text.ElideRight
                    //     visible: root.activeWindow.length > 0
                    // }

                    Item {
                        Layout.fillWidth: true
                    }

                    // Date + time in one item (calendar icon, then date and
                    // clock). Clicking opens the in-shell calendar popup.
                    Rectangle {
                        id: clockButton
                        Layout.preferredWidth: clockRow.implicitWidth + 12
                        Layout.preferredHeight: 30
                        radius: 8
                        color: (clockMouse.containsMouse || (root.calendarOpen && root.calendarScreen === bar.screen.name)) ? Qt.rgba(1, 1, 1, 0.12) : "transparent"

                        Row {
                            id: clockRow
                            anchors.centerIn: parent
                            spacing: 11
                            Text {
                                text: Glyphs.calendar
                                color: root.accent
                                font.pixelSize: root.fontSize
                                font.family: root.fontFamily
                            }
                            Text {
                                text: Qt.formatDateTime(clock.date, "ddd d MMM  HH:mm")
                                color: root.textMain
                                font.pixelSize: root.fontSize
                                font.family: root.fontFamily
                                font.bold: true
                            }
                        }

                        MouseArea {
                            id: clockMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.showTooltip("Calendar — click to open", bar.screen.name, clockButton)
                            onExited: root.hideTooltip()
                            onPressed: root.hideTooltip()
                            onClicked: {
                                if (root.calendarOpen && root.calendarScreen === bar.screen.name) {
                                    root.closeCalendar();
                                } else {
                                    root.openCalendar(bar.screen.name);
                                }
                            }
                        }
                    }

                    // Notification center bell: opens the persisted history
                    // popup (DND toggle + Clear all). Switches to a bell-slash
                    // glyph while Do not disturb is active.
                    Rectangle {
                        id: notifButton
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        radius: 8
                        color: (notifMouse.containsMouse || (root.notificationCenterOpen && root.notificationCenterScreen === bar.screen.name)) ? Qt.rgba(1, 1, 1, 0.12) : "transparent"

                        Text {
                            anchors.centerIn: parent
                            text: NotificationService.dndEnabled
                                ? Glyphs.bellOff
                                : Glyphs.bell
                            color: NotificationService.dndEnabled ? root.accentWarm : root.accent
                            font.pixelSize: 14
                            font.family: root.fontFamily
                        }

                        MouseArea {
                            id: notifMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.showTooltip(NotificationService.dndEnabled
                                ? "Do not disturb on — click to open notifications"
                                : "Notifications — click to open", bar.screen.name, notifButton)
                            onExited: root.hideTooltip()
                            onPressed: root.hideTooltip()
                            onClicked: {
                                if (root.notificationCenterOpen && root.notificationCenterScreen === bar.screen.name) {
                                    root.closeNotificationCenter();
                                } else {
                                    root.openNotificationCenter(bar.screen.name);
                                }
                            }
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                    }

                    // Battery (UPower DisplayDevice): percentage + state-aware
                    // glyph; hidden on desktops and systems without a laptop
                    // battery. Reactive over D-Bus, no polling.
                    Row {
                        id: batteryControl
                        visible: root.batteryVisible
                        spacing: 6
                        Text {
                            text: root.batteryGlyph()
                            color: root.batteryColor()
                            font.pixelSize: root.fontSize + 1
                            font.family: root.fontFamily
                        }
                        Text {
                            text: root.batteryPercent + "%"
                            color: root.textMain
                            font.pixelSize: root.fontSize
                            font.family: root.fontFamily
                        }

                        HoverHandler {
                            onHoveredChanged: {
                                if (hovered)
                                    root.showTooltip(root.batteryTooltip(), bar.screen.name, batteryControl)
                                else
                                    root.hideTooltip()
                            }
                        }
                    }

                    // Volume control for the default PipeWire sink. Left click
                    // opens the in-shell audio picker (output switching +
                    // active-output volume), right click toggles mute, and
                    // the wheel adjusts the volume.
                    Rectangle {
                        id: volumeControl
                        visible: root.hasAudioSink
                        Layout.preferredWidth: volumeRow.implicitWidth + 12
                        Layout.preferredHeight: 30
                        radius: 8
                        color: volumeMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : "transparent"

                        Row {
                            id: volumeRow
                            anchors.centerIn: parent
                            spacing: 6
                            Text {
                                text: root.volumeGlyph()
                                color: root.muted ? root.textDim : root.accent
                                font.pixelSize: root.fontSize + 1
                                font.family: root.fontFamily
                            }
                            Text {
                                text: root.muted ? "Muted" : root.volumePercent + "%"
                                color: root.muted ? root.textDim : root.textMain
                                font.pixelSize: root.fontSize
                                font.family: root.fontFamily
                            }
                        }

                        MouseArea {
                            id: volumeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.showTooltip(root.volumeTooltip(), bar.screen.name, volumeControl)
                            onExited: root.hideTooltip()
                            onPressed: root.hideTooltip()
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton) {
                                    root.toggleMute();
                                } else {
                                    root.openAudioPicker(bar.screen.name);
                                }
                            }
                            onWheel: wheel => {
                                if (wheel.angleDelta.y > 0) {
                                    root.stepVolume(0.1);
                                } else if (wheel.angleDelta.y < 0) {
                                    root.stepVolume(-0.1);
                                }
                            }
                        }
                    }

                    // Microphone mute indicator: shown only while the default
                    // source is muted. Mic toggling (XF86AudioMicMute / the
                    // mic IPC) deliberately has no popup — this glyph is the
                    // feedback.
                    Text {
                        visible: root.micMuted
                        text: Glyphs.micOff
                        color: root.textDim
                        font.pixelSize: root.fontSize + 1
                        font.family: root.fontFamily
                    }

                    // Brightness: sun glyph + level (laptop backlight, or
                    // DDC/CI monitors via ddcutil). Hidden when nothing is
                    // controllable. Click opens the slider popup.
                    Rectangle {
                        id: brightnessControl
                        visible: BrightnessService.controlAvailable
                        Layout.preferredWidth: brightRow.implicitWidth + 12
                        Layout.preferredHeight: 30
                        radius: 8
                        color: brightMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : "transparent"

                        Row {
                            id: brightRow
                            anchors.centerIn: parent
                            spacing: 6

                            Text {
                                // nf-md-brightness
                                text: Glyphs.brightness
                                color: root.accent
                                font.pixelSize: root.fontSize + 1
                                font.family: root.fontFamily
                            }

                            Text {
                                text: BrightnessService.level + "%"
                                color: root.textMain
                                font.pixelSize: root.fontSize
                                font.family: root.fontFamily
                            }
                        }

                        MouseArea {
                            id: brightMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.showTooltip(root.brightnessTooltip(), bar.screen.name, brightnessControl)
                            onExited: root.hideTooltip()
                            onPressed: root.hideTooltip()
                            onClicked: {
                                root.closeModals();
                                root.openBrightnessPicker(bar.screen.name);
                            }
                        }
                    }

                    // Bluetooth status: dim with the radio off, accent when
                    // the radio is on, accent plus a dot while a device is
                    // connected. Hidden entirely when no adapter exists.
                    // Click opens the device picker.
                    Rectangle {
                        id: bluetoothControl
                        visible: Bluetooth.defaultAdapter !== null
                        Layout.preferredWidth: btRow.implicitWidth + 10
                        Layout.preferredHeight: 30
                        radius: 8
                        color: bluetoothMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : "transparent"

                        Row {
                            id: btRow
                            anchors.centerIn: parent
                            spacing: 3

                            Text {
                                // nf-md-bluetooth
                                text: Glyphs.bluetooth
                                color: Bluetooth.defaultAdapter && Bluetooth.defaultAdapter.enabled ? root.accent : root.textDim
                                font.pixelSize: root.fontSize + 1
                                font.family: root.fontFamily
                            }

                            Text {
                                text: "●"
                                visible: root.bluetoothConnected
                                color: root.accent
                                font.pixelSize: root.fontSize - 2
                            }
                        }

                        MouseArea {
                            id: bluetoothMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.showTooltip(root.bluetoothTooltip(), bar.screen.name, bluetoothControl)
                            onExited: root.hideTooltip()
                            onPressed: root.hideTooltip()
                            onClicked: {
                                root.closeModals();
                                root.openBluetoothPicker(bar.screen.name);
                            }
                        }
                    }

                    // Network status (replaces nm-applet's tray icon):
                    // ethernet glyph while wired, signal bars + percent on
                    // Wi-Fi, dimmed with no connectivity. Click opens the
                    // network picker.
                    Rectangle {
                        id: networkControl
                        visible: NetworkService.hasEthernetHardware || NetworkService.hasWifiDevice
                        Layout.preferredWidth: networkRow.implicitWidth + 12
                        Layout.preferredHeight: 30
                        radius: 8
                        color: networkMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : "transparent"

                        Row {
                            id: networkRow
                            anchors.centerIn: parent
                            spacing: 6

                            Text {
                                text: root.currentWifi !== null ? root.signalBars(root.currentWifi.signal) : Glyphs.ethernet
                                color: NetworkService.globalState === "disconnected" ? root.textDim : root.accent
                                font.pixelSize: root.fontSize + 1
                                font.family: root.fontFamily
                            }

                            Text {
                                text: root.currentWifi !== null ? root.currentWifi.signal + "%" : ""
                                visible: root.currentWifi !== null
                                color: root.textMain
                                font.pixelSize: root.fontSize
                                font.family: root.fontFamily
                            }
                        }

                        MouseArea {
                            id: networkMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.showTooltip(root.networkTooltip(), bar.screen.name, networkControl)
                            onExited: root.hideTooltip()
                            onPressed: root.hideTooltip()
                            onClicked: {
                                root.closePowerMenu();
                                root.openNetworkPicker(bar.screen.name);
                            }
                        }
                    }

                    // System tray (StatusNotifierItem applets, e.g. udiskie).
                    // Kept adjacent to the volume control as one status cluster.
                    Row {
                        spacing: 6
                        visible: root.hasTrayItems
                        Repeater {
                            model: root.visibleTrayItems
                            delegate: Item {
                                id: trayItem
                                required property var modelData
                                width: 20
                                height: 20

                                // Known applets render as Nerd Font glyphs
                                // (root.trayGlyph) for consistency with the
                                // rest of the bar; everything else uses the
                                // applet's own theme icon.
                                readonly property string glyph: root.trayGlyph(modelData)

                                Text {
                                    anchors.centerIn: parent
                                    visible: trayItem.glyph !== ""
                                    text: trayItem.glyph
                                    color: root.trayGlyphColor(modelData)
                                    font.family: root.fontFamily
                                    font.pixelSize: 15
                                }

                                Image {
                                    anchors.centerIn: parent
                                    visible: trayItem.glyph === ""
                                    width: 16
                                    height: 16
                                    source: modelData.icon
                                    sourceSize: Qt.size(16, 16)
                                    smooth: true
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    onEntered: root.showTooltip(root.trayTooltip(modelData), bar.screen.name, trayItem)
                                    onExited: root.hideTooltip()
                                    onPressed: root.hideTooltip()
                                    onClicked: mouse => {
                                        var wantsMenu = (mouse.button === Qt.RightButton) || (modelData.onlyMenu && modelData.hasMenu);
                                        if (wantsMenu && modelData.hasMenu) {
                                            var pos = trayItem.mapToItem(bar.contentItem, 0, trayItem.height);
                                            modelData.display(bar, pos.x, pos.y);
                                        } else if (mouse.button === Qt.RightButton) {
                                            modelData.secondaryActivate();
                                        } else {
                                            modelData.activate();
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Caffeine / stay-awake indicator: shown only while idle
                    // handling is suppressed (power menu's Stay awake row or
                    // `ipc call idle disable|toggle`). Clicking restores it.
                    Rectangle {
                        id: caffeineIndicator
                        visible: !IdleService.enabled
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        radius: 8
                        color: caffeineMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : "transparent"

                        Text {
                            anchors.centerIn: parent
                            text: Glyphs.coffee
                            color: root.accentWarm
                            font.pixelSize: 14
                            font.family: root.fontFamily
                        }

                        MouseArea {
                            id: caffeineMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.showTooltip("Stay awake on — click to restore idle", bar.screen.name, caffeineIndicator)
                            onExited: root.hideTooltip()
                            onPressed: root.hideTooltip()
                            onClicked: IdleService.toggle()
                        }
                    }

                    Rectangle {
                        width: 1
                        height: 16
                        color: root.glassBorder
                    }

                    // Power options button (far right)
                    Rectangle {
                        id: powerButton
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        radius: 8
                        color: (powerMouse.containsMouse || (root.powerMenuOpen && root.powerMenuScreen === bar.screen.name)) ? Qt.rgba(1, 1, 1, 0.12) : "transparent"

                        Text {
                            anchors.centerIn: parent
                            text: Glyphs.power
                            color: (root.powerMenuOpen && root.powerMenuScreen === bar.screen.name) ? root.accentWarm : root.accent
                            font.pixelSize: 15
                            font.family: root.fontFamily
                        }

                        MouseArea {
                            id: powerMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onEntered: root.showTooltip("Power menu — click to open", bar.screen.name, powerButton)
                            onExited: root.hideTooltip()
                            onPressed: root.hideTooltip()
                            onClicked: {
                                if (root.powerMenuOpen && root.powerMenuScreen === bar.screen.name) {
                                    root.closePowerMenu();
                                } else {
                                    root.openPowerMenu(bar.screen.name);
                                }
                            }
                        }
                    }
                }
            }

            // Helper process for workspace switching (reused)
            Process {
                id: wsSwitch
                command: ["true"]
            }
        }
    }

    // --- Shared tooltip overlay -------------------------------------------------
    // One transparent strip per screen, just tall enough for the bar and the
    // tooltip below it. An empty mask sets Qt.WindowTransparentForInput, and
    // focusable: false sets keyboard interactivity to none, so the overlay
    // never intercepts clicks or focus. It renders above the bar and normal
    // windows, and only the panel for tooltipScreen is visible.
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: tooltipOverlay
            required property var modelData

            screen: modelData

            anchors {
                top: true
                left: true
                right: true
            }

            implicitHeight: Theme.barHeight + 96
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            aboveWindows: true
            focusable: false
            mask: Region {}

            visible: root.tooltipText !== "" && root.tooltipScreen === modelData.name

            Rectangle {
                id: tooltipBox
                readonly property real maxTextWidth: Math.max(80, Math.min(420, tooltipOverlay.width - 40))

                x: Math.max(8, Math.min(tooltipOverlay.width - width - 8,
                    root.tooltipX - width / 2))
                y: root.tooltipY
                width: Math.min(tooltipLabel.implicitWidth, maxTextWidth) + 20
                height: tooltipLabel.implicitHeight + 12
                radius: 8
                color: root.fuzzelBackground
                border.width: 1
                border.color: root.fuzzelBorder

                Text {
                    id: tooltipLabel
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, tooltipBox.maxTextWidth)
                    text: root.tooltipText
                    color: root.textMain
                    font.family: root.fontFamily
                    font.pixelSize: root.fontSize - 1
                    elide: Text.ElideRight
                }
            }
        }
    }

    // --- Notification stack ----------------------------------------------------
    // One PanelWindow per monitor, always visible, floating above content
    // (no exclusive zone). Each panel filters to notifications that spawned
    // on its own screen, so popups stay pinned to whichever monitor was
    // focused when they arrived. Cards auto-expire per the sender's timeout
    // (hover pauses the timer) and honour the synchronous-replace and
    // progress hints (mako compatibility); the stack is capped at
    // NotificationService.maxVisiblePopups. Replaces mako.
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: notifPanel
            required property var modelData
            screen: modelData

            anchors {
                top: true
                right: true
            }
            // Push the stack below the bar.
            margins {
                top: Theme.barHeight + 4
                right: 8
            }

            implicitWidth: 376
            implicitHeight: notifColumn.implicitHeight + 8

            color: "transparent"
            // Don't reserve screen space for this panel; it should float
            // above content rather than push it.
            exclusionMode: ExclusionMode.Ignore

            Column {
                id: notifColumn
                anchors {
                    top: parent.top
                    right: parent.right
                    margins: 4
                }
                spacing: 8

                Repeater {
                    // ScriptModel, not the bare array: a JS array handed
                    // straight to a Repeater destroys and recreates EVERY
                    // delegate on each reassignment — and this array is
                    // rebuilt on every arrival, expiry and dismissal.
                    // ScriptModel diffs instead, so only genuinely new
                    // cards are built and the slide-in animation only runs
                    // for those.
                    model: ScriptModel {
                        // Show only notifications that:
                        //   1) are currently in the popup stack (popupIds), AND
                        //   2) were spawned on THIS panel's screen.
                        values: {
                            const all = NotificationService.trackedNotifications.values;
                            const ids = NotificationService.popupIds;
                            const screens = NotificationService.notificationScreens;
                            const myScreen = notifPanel.modelData ? notifPanel.modelData.name : "";
                            const out = [];
                            for (let i = 0; i < all.length; i++) {
                                const n = all[i];
                                if (ids.indexOf(n.id) >= 0 && screens[n.id] === myScreen) {
                                    out.push(n);
                                }
                            }
                            return out;
                        }
                    }

                    delegate: NotificationCard {
                        required property var modelData
                        notif: modelData
                        mode: "popup"
                    }
                }
            }
        }
    }

    // Polkit authentication prompt: one panel per monitor, visible only on
    // the focused one. Overlay layer with exclusive keyboard focus, so an
    // auth prompt can take every keystroke away from whatever was focused;
    // clicking outside refocuses rather than dismisses. Driven entirely by
    // PolkitService — no IPC, no keybind. Replaces polkit-gnome.
    Variants {
        model: Quickshell.screens

        PolkitDialog {
            focusedOutput: root.focusedOutput
        }
    }

    // Network picker: same per-screen pattern as the power menu — open on
    // the screen whose bar widget was clicked. Wired rows, the Wi-Fi radio
    // toggle, the scanned list with an inline password field, and an
    // nm-connection-editor launcher. Replaces nm-applet's menu.
    Variants {
        model: Quickshell.screens

        NetworkPopup {
            open: root.networkPickerOpen && root.networkPickerScreen === modelData.name
            onCloseRequested: root.closeNetworkPicker()
        }
    }

    // Bluetooth picker: same per-screen pattern. Adapter power, scan, and
    // the device list (connect/disconnect/pair/forget with confirm) over
    // the native Quickshell.Bluetooth module. Replaces blueman-manager.
    Variants {
        model: Quickshell.screens

        BluetoothPopup {
            open: root.bluetoothPickerOpen && root.bluetoothPickerScreen === modelData.name
            onCloseRequested: root.closeBluetoothPicker()
        }
    }

    // Brightness picker: same per-screen pattern — a slider row per
    // controllable display (laptop backlight or DDC/CI monitors).
    Variants {
        model: Quickshell.screens

        BrightnessPopup {
            open: root.brightnessPickerOpen && root.brightnessPickerScreen === modelData.name
            onCloseRequested: root.closeBrightnessPicker()
        }
    }

    // Audio output picker: per-screen modal opened by clicking the bar's
    // volume widget. Lists PipeWire sinks (click switches the default),
    // active-output volume slider, and a pavucontrol footer for per-app
    // mixing and output profiles.
    Variants {
        model: Quickshell.screens

        AudioPopup {
            open: root.audioPickerOpen && root.audioPickerScreen === modelData.name
            onCloseRequested: root.closeAudioPicker()
        }
    }

    // Notification center: per-screen modal opened by clicking the bar
    // bell. Scrollable persisted history, DND toggle and Clear all.
    Variants {
        model: Quickshell.screens

        NotificationCenter {
            open: root.notificationCenterOpen && root.notificationCenterScreen === modelData.name
            onCloseRequested: root.closeNotificationCenter()
        }
    }

    // Calendar popup: per-screen modal opened by clicking the bar's
    // date/time. Month grid with today highlighted; arrows change months,
    // T jumps back to today, Esc or the backdrop closes it.
    Variants {
        model: Quickshell.screens

        CalendarPopup {
            open: root.calendarOpen && root.calendarScreen === modelData.name
            onCloseRequested: root.closeCalendar()
        }
    }

    // App launcher: one panel per monitor, visible only on the focused
    // one; overlay layer with exclusive keyboard focus so every keystroke
    // lands in the search field. Frecency-ranked, with "=" calculator and
    // "?" web-search query modes. Mod+D and the bar's logo button open it.
    // Replaces fuzzel's launcher role.
    Variants {
        model: Quickshell.screens

        Launcher {
            focusedOutput: root.focusedOutput
        }
    }

    // Clipboard history: same per-screen pattern as the launcher; Enter
    // copies the selection back to the clipboard via wl-copy, Shift+Del
    // removes entries (cliphist-backed). Replaces the
    // `cliphist list | fuzzel --dmenu` pipeline behind Mod+V.
    Variants {
        model: Quickshell.screens

        ClipboardPopup {
            focusedOutput: root.focusedOutput
        }
    }

    // Wallpaper picker: the shared picker idiom, listing
    // ~/Pictures/wallpapers and handing the choice to WallpaperService,
    // which persists it and applies it through awww. Replaces the fuzzel
    // --dmenu step inside the old script (Mod+P).
    Variants {
        model: Quickshell.screens

        WallpaperPopup {
            open: root.wallpaperPickerOpen && root.wallpaperPickerScreen === modelData.name
            onCloseRequested: root.closeWallpaperPicker()
        }
    }

    // Power menu: centered full-screen modal overlay styled with the Fuzzel
    // palette. Escape and clicking the backdrop close it; Up/Down move the
    // selection and Return/Enter runs the selected action.
    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: powerOverlay
            required property var modelData
            screen: modelData
            visible: root.powerMenuOpen && root.powerMenuScreen === modelData.name
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            exclusionMode: ExclusionMode.Ignore
            aboveWindows: true
            focusable: true
            color: "transparent"

            onVisibleChanged: {
                if (visible) {
                    powerFocus.forceActiveFocus();
                }
            }

            Rectangle {
                id: powerBackdrop
                anchors.fill: parent
                color: Qt.rgba(0, 0, 0, 0.35)

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.closePowerMenu()
                }

                FocusScope {
                    id: powerFocus
                    anchors.fill: parent
                    focus: true
                    Keys.onEscapePressed: root.closePowerMenu()
                    Keys.onUpPressed: root.movePowerSelection(-1)
                    Keys.onDownPressed: root.movePowerSelection(1)
                    Keys.onReturnPressed: root.runPowerSelection()
                    Keys.onEnterPressed: root.runPowerSelection()

                    Rectangle {
                        id: powerCard
                        anchors.centerIn: parent
                        width: 360
                        height: powerColumn.implicitHeight + 32
                        radius: 14
                        color: root.fuzzelBackground
                        border.width: 2
                        border.color: root.fuzzelBorder

                        // Swallow clicks inside the card so they do not close it.
                        MouseArea {
                            anchors.fill: parent
                        }

                        Column {
                            id: powerColumn
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 24
                            anchors.rightMargin: 24
                            spacing: 2

                            Repeater {
                                model: root.powerActions
                                delegate: Rectangle {
                                    id: powerRow
                                    required property var modelData
                                    required property int index
                                    width: powerColumn.width
                                    height: 42
                                    radius: 8
                                    color: root.powerMenuIndex === index ? root.fuzzelSelection : Qt.rgba(1, 1, 1, 0)

                                    Row {
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        anchors.leftMargin: 14
                                        spacing: 14

                                        Text {
                                            width: 22
                                            horizontalAlignment: Text.AlignHCenter
                                            text: modelData.icon
                                            color: root.powerMenuIndex === powerRow.index ? root.accentWarm : root.accent
                                            font.pixelSize: 18
                                            font.family: root.fontFamily
                                        }

                                        Text {
                                            text: modelData.label
                                            color: root.textMain
                                            font.pixelSize: 13
                                            font.family: root.fontFamily
                                        }
                                    }

                                    Text {
                                        visible: (modelData.status || "") !== ""
                                        anchors.right: parent.right
                                        anchors.rightMargin: 14
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.status || ""
                                        color: root.accentWarm
                                        font.pixelSize: 11
                                        font.family: root.fontFamily
                                    }

                                    MouseArea {
                                        id: powerRowMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onEntered: root.powerMenuIndex = powerRow.index
                                        onClicked: root.runPowerAction(powerRow.index)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // --- Session lock --------------------------------------------------------
    // In-shell ext-session-lock screen NOT inside a Variants block:
    // WlSessionLock is per-shell and fans out one surface per screen
    // via its `surface` Component. PAM authenticates against /etc/pam.d/qslock.
    Lock { }

    // `qs -p ~/.config/quickshell ipc call lock open` locks the session
    // (idempotent). The Niri Mod+Shift+L binding calls this instead of
    // spawning a lock process, so the running shell stays the single
    // source of truth and the lock survives hot-reloads. Function
    // signatures must stay typed or the handler is not registered.
    IpcHandler {
        target: "lock"
        function open(): void {
            LockService.lock();
        }
    }

    // --- Idle + suspend services ----------------------------------------------
    // Bootstrapped from here because QML singletons are lazy: an
    // uninstantiated IdleService never arms its IdleMonitor, and an
    // uninstantiated SleepService never takes its logind delay inhibitor,
    // so suspend would go back to racing the lock. The binding feeds the
    // idle cycle's DPMS blank into the lock screen's blind-input guard
    // (LockService.screensBlanked; see the note there for why it is wired
    // here rather than inside qs.lock).
    Component.onCompleted: {
        LockService.screensBlanked = Qt.binding(() => IdleService.monitorsBlanked);
        // Anchor new notification popups to the focused monitor, derived
        // from the bar's workspace poll (root.focusedOutput). Empty until
        // the first poll, in which case the service uses the first screen.
        NotificationService.currentScreen = Qt.binding(() => root.focusedOutput);
        IdleService.bootstrap();
        SleepService.bootstrap();
        // A lazy polkit agent is one that never registers with polkitd.
        PolkitService.bootstrap();
        // A lazy brightness service is one that never detects its displays.
        BrightnessService.bootstrap();
        // Bind the PipeWire sink list so output state is live when the picker opens.
        AudioService.bootstrap();
        // Load the persisted wallpaper and apply it once awww-daemon is up.
        WallpaperService.bootstrap();
    }

    // IPC: `qs ipc call idle status` is the diagnostic for "why didn't the
    // screen lock" — it names inhibit holders first, because an app holding
    // one is the answer far more often than a misread timeout.
    // enable/disable/toggle are the stay-awake switch (also surfaced by the
    // power menu's Stay awake row and the bar's coffee indicator); blank
    // forces the DPMS stage without waiting for idle.
    IpcHandler {
        target: "idle"
        function status(): string {
            return IdleService.statusText();
        }
        function enable(): void {
            IdleService.setEnabled(true);
        }
        function disable(): void {
            IdleService.setEnabled(false);
        }
        function toggle(): void {
            IdleService.toggle();
        }
        function blank(): void {
            IdleService.blankNow();
        }
    }

    // IPC: `qs ipc call sleep status` reports the delay inhibitor and the
    // logind watcher state.
    IpcHandler {
        target: "sleep"
        function status(): string {
            return SleepService.statusText();
        }
    }

    // IPC for the audio keys: the XF86 binds call these instead of spawning
    // a helper process per keypress. They drive the default sink/source
    // through Quickshell's Pipewire objects, and the bar's volume widget is
    // the live feedback — left-clicking it opens the output picker (target
    // "audio" below). Works while the session is locked. Replaces
    // /usr/local/bin/monarch-volume; status functions are the diagnostics.
    IpcHandler {
        target: "volume"
        function up(): void {
            root.stepVolume(0.1);
        }
        function down(): void {
            root.stepVolume(-0.1);
        }
        function mute(): void {
            root.toggleMute();
        }
        function status(): string {
            if (!root.hasAudioSink || !root.audioSink.audio)
                return "no audio output device";
            return (root.muted ? "muted" : "unmuted") + ", " + root.volumePercent + "%";
        }
    }

    // Power profile diagnostics/control: `qs -p ~/.config/quickshell ipc call
    // powerprofile status` reports the active profile and cycle matches
    // clicking the bar indicator.
    IpcHandler {
        target: "powerprofile"
        function status(): string {
            return root.powerProfileName();
        }
        function cycle(): void {
            root.cyclePowerProfile();
        }
    }

    // Battery diagnostic: `qs -p ~/.config/quickshell ipc call battery status`.
    IpcHandler {
        target: "battery"
        function status(): string {
            if (!root.batteryVisible)
                return "unavailable";
            return root.batteryPercent + "% "
                + UPowerDeviceState.toString(root.battery.state).toLowerCase();
        }
    }

    // Audio output picker IPC: `qs -p ~/.config/quickshell ipc call audio toggle`
    // matches clicking the bar's volume widget. `status` reports the
    // default output and the sink count.
    IpcHandler {
        target: "audio"
        function open(): void {
            root.openAudioPicker(root.focusedOutput);
        }
        function close(): void {
            root.closeAudioPicker();
        }
        function toggle(): void {
            if (root.audioPickerOpen)
                root.closeAudioPicker();
            else
                root.openAudioPicker(root.focusedOutput);
        }
        function status(): string {
            return AudioService.statusText();
        }
    }

    IpcHandler {
        target: "mic"
        function toggle(): void {
            if (root.hasAudioSource && root.audioSource.audio)
                root.audioSource.audio.muted = !root.audioSource.audio.muted;
        }
        function mute(): void {
            if (root.hasAudioSource && root.audioSource.audio)
                root.audioSource.audio.muted = true;
        }
        function unmute(): void {
            if (root.hasAudioSource && root.audioSource.audio)
                root.audioSource.audio.muted = false;
        }
        function status(): string {
            if (!root.hasAudioSource || !root.audioSource.audio)
                return "no input device";
            return root.micMuted ? "muted" : "unmuted";
        }
    }

    // IPC: `qs ipc call network status` is the connectivity diagnostic;
    // wifiOn/wifiOff toggle the radio (scripting equivalent of the picker's
    // toggle, and the same control the bar widget exposes).
    IpcHandler {
        target: "network"
        function status(): string {
            return NetworkService.globalState + " | wired " + (NetworkService.wiredConnected ? "connected" : "down") + " | wifi " + (NetworkService.hasWifiDevice ? (NetworkService.wifiEnabled ? "on" : "off") : "absent") + (NetworkService.currentSsid !== "" ? " | " + NetworkService.currentSsid : "") + " | " + NetworkService.wirelessNetworks.length + " networks visible";
        }
        function wifiOn(): void {
            NetworkService.setWifiEnabled(true);
        }
        function wifiOff(): void {
            NetworkService.setWifiEnabled(false);
        }
    }

    // IPC: `qs ipc call bluetooth status` is the adapter/device diagnostic;
    // powerOn/powerOff toggle the radio (scripting equivalent of the
    // picker's switch).
    IpcHandler {
        target: "bluetooth"
        function status(): string {
            const adapter = Bluetooth.defaultAdapter;
            if (!adapter)
                return "no adapter";
            let connected = 0, paired = 0;
            const all = Bluetooth.devices.values;
            for (let i = 0; i < all.length; i++) {
                if (!all[i])
                    continue;
                if (all[i].connected)
                    connected++;
                else if (all[i].paired || all[i].bonded)
                    paired++;
            }
            return (adapter.enabled ? "on" : "off") + " | " + connected + " connected" + " | " + paired + " paired" + (adapter.discovering ? " | scanning" : "");
        }
        function powerOn(): void {
            const a = Bluetooth.defaultAdapter;
            if (!a)
                return;
            // Quickshell refuses to power an rfkill-blocked adapter (and
            // does not expose the block state to QML), so clear it first
            // via rfkill — /dev/rfkill is user-writable in a systemd
            // session (uaccess) — then power on once the unblock has
            // landed. Same pattern as the popup's toggle.
            btUnblockProc.running = true;
        }
        function powerOff(): void {
            if (Bluetooth.defaultAdapter)
                Bluetooth.defaultAdapter.enabled = false;
        }
    }

    // IPC: `qs ipc call brightness status` is the control diagnostic;
    // up/down step all displays by 10%; set takes 0..100. The XF86
    // brightness keys call these. Replaces direct brightnessctl spawns
    // (the service still uses brightnessctl internally for backlights).
    IpcHandler {
        target: "brightness"
        function status(): string {
            return BrightnessService.statusText();
        }
        function up(): void {
            BrightnessService.step(10);
        }
        function down(): void {
            BrightnessService.step(-10);
        }
        function set(level: int): void {
            BrightnessService.setLevel(level);
        }
    }

    // IPC: `qs ipc call launcher toggle` is what Mod+D calls. openWith
    // prefills a query — "=" drops straight into the calculator, "?" into
    // web search. Replaces the fuzzel spawn.
    IpcHandler {
        target: "launcher"
        function open(): void {
            root.closeModals();
            LauncherService.openPopup();
        }
        function close(): void {
            LauncherService.closePopup();
        }
        function toggle(): void {
            if (LauncherService.popupOpen)
                LauncherService.closePopup();
            else {
                root.closeModals();
                LauncherService.openPopup();
            }
        }
        function openWith(prefix: string): void {
            root.closeModals();
            LauncherService.openPopupWithQuery(prefix);
        }
    }

    // IPC: `qs ipc call clipboard toggle` is what Mod+V calls — same flow
    // the old fuzzel-dmenu pipeline served. Replaces
    // `cliphist list | fuzzel --dmenu | cliphist decode | wl-copy`.
    IpcHandler {
        target: "clipboard"
        function open(): void {
            root.closeModals();
            ClipboardService.openPopup();
        }
        function close(): void {
            ClipboardService.closePopup();
        }
        function toggle(): void {
            if (ClipboardService.popupOpen)
                ClipboardService.closePopup();
            else {
                root.closeModals();
                ClipboardService.openPopup();
            }
        }
    }

    // IPC: `qs ipc call wallpaper toggle` is what Mod+P calls.
    IpcHandler {
        target: "wallpaper"
        function open(): void {
            root.openWallpaperPicker(root.focusedOutput);
        }
        function close(): void {
            root.closeWallpaperPicker();
        }
        function toggle(): void {
            if (root.wallpaperPickerOpen)
                root.closeWallpaperPicker();
            else
                root.openWallpaperPicker(root.focusedOutput);
        }
    }

    // rfkill clearer for the bluetooth powerOn IPC handler above. The
    // enable write is delayed ~500ms after the unblock: writing it
    // immediately races Quickshell's rfkill view (which still reports
    // blocked) and logs a spurious "Cannot enable adapter" error even
    // though the unblock landed. Same pattern as the popup's toggle.
    Process {
        id: btUnblockProc
        command: ["rfkill", "unblock", "bluetooth"]
        onExited: btEnableDelay.restart()
    }

    Timer {
        id: btEnableDelay
        interval: 500
        repeat: false
        onTriggered: {
            const a = Bluetooth.defaultAdapter;
            if (a)
                a.enabled = true;
        }
    }
}
