pragma Singleton

// Glyphs.qml
// Central Nerd Font icon codepoints for the Monarch Quickshell modules.
// Do not paste raw private-use-area glyphs into QML: they render as
// tofu/blank in editors without a Nerd Font, are hard to review in diffs,
// and can be silently mangled by copy/paste. Reference a named constant
// instead (import qs; use Glyphs.<name>). Each value carries its Unicode
// codepoint; the comment names the icon where useful.

import QtQuick
import Quickshell

Singleton {
    // ---- Volume (Material Design Icons) ----
    readonly property string volumeOff: String.fromCodePoint(0xF0581)     // volume off
    readonly property string volumeLow: String.fromCodePoint(0xF057F)     // volume low
    readonly property string volumeMedium: String.fromCodePoint(0xF0580)  // volume medium
    readonly property string volumeHigh: String.fromCodePoint(0xF057E)    // volume high

    // ---- Battery (Material Design Icons) ----
    readonly property string batteryCharging: String.fromCodePoint(0xF0084) // nf-md-battery_charging
    readonly property string batteryFull: String.fromCodePoint(0xF0079)     // nf-md-battery
    readonly property string batteryHigh: String.fromCodePoint(0xF0081)     // nf-md-battery_80
    readonly property string batteryMedium: String.fromCodePoint(0xF007F)   // nf-md-battery_60
    readonly property string batteryLow: String.fromCodePoint(0xF007B)      // nf-md-battery_20
    readonly property string batteryAlert: String.fromCodePoint(0xF0083)    // nf-md-battery_alert

    // ---- Power profile (Material Design Icons) ----
    readonly property string powerSaver: String.fromCodePoint(0xF032A)       // leaf
    readonly property string powerBalanced: String.fromCodePoint(0xF029A)    // gauge
    readonly property string powerPerformance: String.fromCodePoint(0xF04C5) // speedometer

    // ---- Bar / status ----
    readonly property string launcher: String.fromCodePoint(0xF085A)      // apps / launcher logo
    readonly property string cpu: String.fromCodePoint(0xF4BC)            // CPU
    readonly property string memory: String.fromCodePoint(0xEFC5)         // memory
    readonly property string micOff: String.fromCodePoint(0xF036E)        // microphone off
    readonly property string ethernet: String.fromCodePoint(0xF0200)      // nf-md-ethernet
    readonly property string bluetooth: String.fromCodePoint(0xF00AF)     // nf-md-bluetooth
    readonly property string brightness: String.fromCodePoint(0xF05DC)    // nf-md-brightness
    readonly property string calendar: String.fromCodePoint(0xF073)       // fa-calendar
    readonly property string usbDrive: String.fromCodePoint(0xF129E)      // nf-md-usb_flash_drive
    readonly property string bell: String.fromCodePoint(0xF0F3)           // fa-bell
    readonly property string bellOff: String.fromCodePoint(0xF1F6)        // fa-bell-slash
    readonly property string coffee: String.fromCodePoint(0xF0F4)         // fa-coffee (stay awake)
    readonly property string power: String.fromCodePoint(0xF0425)         // power button

    // ---- Power menu ----
    readonly property string lock: String.fromCodePoint(0xF023)           // fa-lock
    readonly property string logout: String.fromCodePoint(0xF08B)         // fa-sign-out
    readonly property string suspend: String.fromCodePoint(0xF186)        // suspend
    readonly property string reboot: String.fromCodePoint(0xF021)         // reboot
    readonly property string shutdown: String.fromCodePoint(0xF011)       // power off

    // ---- Pickers / dialogs ----
    readonly property string image: String.fromCodePoint(0xF02E9)         // nf-md-image
    readonly property string formatText: String.fromCodePoint(0xF0284)    // nf-md-format_text
    readonly property string trash: String.fromCodePoint(0xF01B4)         // nf-md-delete
    readonly property string check: String.fromCodePoint(0xF012C)         // nf-md-check
    readonly property string polkitLock: String.fromCodePoint(0xF033E)    // polkit prompt lock
}
