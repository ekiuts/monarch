pragma Singleton

// AudioService.qml
// Monarch-native audio output (sink) list + default-output switching over
// Quickshell's native Pipewire module. No helper process, no pactl/wpctl
// parsing. PwObjectTracker binds every output so volume/mute stay live.

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

Singleton {
    id: root

    // Hardware and virtual sinks only: drop application streams and nodes
    // without an audio interface.
    readonly property var outputs: {
        const all = Pipewire.nodes.values;
        const out = [];
        for (let i = 0; i < all.length; i++) {
            const node = all[i];
            if (node && node.isSink && !node.isStream && node.audio)
                out.push(node);
        }
        return out;
    }

    readonly property var defaultSink: Pipewire.defaultAudioSink
    readonly property bool hasOutputs: outputs.length > 0

    PwObjectTracker {
        objects: root.outputs
    }

    function bootstrap() {
        // Referencing outputs forces the singleton (and its tracker) to
        // instantiate from shell.qml's Component.onCompleted.
        return root.outputs.length;
    }

    function displayName(node) {
        if (!node)
            return "";
        return node.description || node.nickname || node.name || "Audio output";
    }

    function isDefault(node) {
        const current = Pipewire.defaultAudioSink;
        return !!(current && node && current.id === node.id);
    }

    function setDefaultSink(node) {
        if (node && node.isSink)
            Pipewire.preferredDefaultAudioSink = node;
    }

    function volumePercent(node) {
        if (!node || !node.audio)
            return 0;
        return Math.round(node.audio.volume * 100);
    }

    function isMuted(node) {
        return !!(node && node.audio && node.audio.muted);
    }

    function setVolumePercent(node, pct) {
        if (!node || !node.audio)
            return;
        const clamped = Math.max(0, Math.min(100, pct));
        node.audio.volume = clamped / 100;
    }

    function statusText() {
        const current = Pipewire.defaultAudioSink;
        const count = root.outputs.length;
        if (!current)
            return "no audio output device | " + count + " outputs";
        return root.displayName(current)
            + (root.isMuted(current) ? " (muted)" : " | " + root.volumePercent(current) + "%")
            + " | " + count + " outputs";
    }
}
