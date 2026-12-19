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
    // Map of cliphist entry id -> "file:///run/user/.../fledge-clip-previews-.../<id>.<ext>"
    property var previews: ({})
    property var pending: ({})
    readonly property string previewDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp")
        + "/fledge-clip-previews-" + (Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || "default")
    signal changed()

    function entryId(line) {
        const idx = line.indexOf("\t");
        return idx > 0 ? line.slice(0, idx) : "";
    }
    function entryText(line) {
        const idx = line.indexOf("\t");
        return idx > 0 ? line.slice(idx + 1) : line;
    }
    function imageInfo(text) {
        const m = text.match(/^\[\[\s*binary data\s+(.+?)\s+(png|jpe?g|webp|gif|bmp)\s+(\d+x\d+)\s*\]\]$/i);
        if (!m) return null;
        return { size: m[1], ext: m[2].toLowerCase(), dims: m[3] };
    }
    function isImage(line) { return imageInfo(entryText(line)) !== null; }
    function previewUrl(line) {
        const id = entryId(line);
        return (id && root.previews[id]) ? root.previews[id] : "";
    }
    function ensurePreview(line) {
        const id = entryId(line);
        const info = imageInfo(entryText(line));
        if (!id || !info) return;
        if (root.previews[id] || root.pending[id]) return;
        const p = Object.assign({}, root.pending);
        p[id] = true;
        root.pending = p;
        const outPath = root.previewDir + "/" + id + "." + info.ext;
        const proc = previewDecoder.createObject(root, { entryId: id, line: line, outPath: outPath });
        proc.running = true;
    }

    Component {
        id: previewDecoder
        Process {
            property string entryId: ""
            property string line: ""
            property string outPath: ""
            command: ["sh", "-c", 'mkdir -p "$(dirname "$2")" && { [ -s "$2" ] || printf "%s" "$1" | cliphist decode > "$2"; }', "sh", line, outPath]
            onExited: code => {
                const p = Object.assign({}, root.pending);
                delete p[entryId];
                root.pending = p;
                if (code === 0) {
                    const next = Object.assign({}, root.previews);
                    next[entryId] = "file://" + outPath;
                    root.previews = next;
                }
                destroy();
            }
        }
    }

    // Clear cliphist and preview cache once per Hyprland session before starting the watcher.
    Process {
        id: sessionInit
        command: ["sh", "-c", 'if (set -C; : > "${XDG_RUNTIME_DIR:?}/fledge-clip-wipe-${HYPRLAND_INSTANCE_SIGNATURE:?}") 2>/dev/null; then cliphist wipe; rm -rf "$1"; fi', "sh", root.previewDir]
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
        const id = entryId(line);
        const info = imageInfo(entryText(line));
        Quickshell.execDetached(["sh", "-c", 'printf "%s" "$1" | cliphist delete', "sh", line]);
        if (id && info) {
            Quickshell.execDetached(["rm", "-f", root.previewDir + "/" + id + "." + info.ext]);
            if (root.previews[id]) {
                const next = Object.assign({}, root.previews);
                delete next[id];
                root.previews = next;
            }
        }
        entries = entries.filter(e => e !== line);
        changed();
    }
    function clear() {
        Quickshell.execDetached(["cliphist", "wipe"]);
        Quickshell.execDetached(["rm", "-rf", root.previewDir]);
        previews = ({});
        pending = ({});
        entries = [];
        changed();
    }
}
