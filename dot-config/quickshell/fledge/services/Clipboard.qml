pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Per-session clipboard history via cliphist. The shell owns the
// `wl-paste --watch` store process and clears cliphist once per Hyprland
// session (guarded by a noclobber marker so a shell restart keeps this
// session's history intact).
Singleton {
    id: root
    property var entries: []          // raw `cliphist list` lines: "<id>\t<preview>"
    property bool ready: false
    signal changed()

    // Clear cliphist once per Hyprland session before starting the watcher.
    Process {
        id: sessionInit
        command: ["sh", "-c", 'if (set -C; : > "${XDG_RUNTIME_DIR:?}/fledge-clip-wipe-${HYPRLAND_INSTANCE_SIGNATURE:?}") 2>/dev/null; then cliphist wipe; fi', "sh"]
        running: true
        onExited: {
            root.ready = true;
            store.running = true;
            root.refresh();
        }
    }

    Process {
        id: store
        command: ["wl-paste", "--watch", "sh", "-c", 'cliphist store && printf "1\\n"']
        running: false
        stdout: SplitParser { onRead: _ => root.refresh() }
        onExited: if (root.ready) restart.start()     // e.g. compositor restart; try again shortly
    }
    Timer { id: restart; interval: 2000; onTriggered: if (root.ready) store.running = true }

    Process {
        id: lister
        command: ["cliphist", "list"]
        stdout: StdioCollector { onStreamFinished: { root.entries = text.split("\n").filter(l => l.length); root.changed(); } }
    }
    function refresh() { if (!lister.running) lister.running = true; }
    // wl-copy stays running to serve the selection: as its own uwsm app unit, so a
    // shell restart doesn't take the clipboard with it (EmojiMode does the same).
    function copy(line) { Quickshell.execDetached(["uwsm", "app", "--", "sh", "-c", 'printf "%s" "$1" | cliphist decode | wl-copy', "sh", line]); }
    function remove(line) {
        Quickshell.execDetached(["sh", "-c", 'printf "%s" "$1" | cliphist delete', "sh", line]);
        entries = entries.filter(e => e !== line);
        changed();
    }
    function clear() {
        Quickshell.execDetached(["cliphist", "wipe"]);
        entries = [];
        changed();
    }
}
