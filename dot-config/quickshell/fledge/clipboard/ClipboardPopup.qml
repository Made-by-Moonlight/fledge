import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import QtQuick.Layouts
import "../theme"
import "../services"
import "../components"
import "../launcher/Fuzzy.js" as Fuzzy

// Top bar dropdown for per-session clipboard history (backed by services/Clipboard.qml).
PanelWindow {
    id: win
    readonly property bool barTop: Settings.barPosition !== "bottom"
    property var openScreen: ShellState.mainScreen
    property real openAnchorX: -1
    property bool opened: false
    property string query: ""
    property var items: []

    Connections {
        target: ShellState
        function onClipboardOpenChanged() {
            if (ShellState.clipboardOpen) {
                win.openScreen = ShellState.clipboardScreen ?? ShellState.mainScreen;
                win.openAnchorX = ShellState.clipboardAnchorX;
            }
            win.opened = ShellState.clipboardOpen;
        }
    }
    Connections {
        target: Clipboard
        function onChanged() { if (win.opened) win.rebuild(); }
    }

    function rebuild() {
        items = Clipboard.entries
            .map(l => {
                const id = Clipboard.entryId(l);
                const text = Clipboard.entryText(l);
                const img = Clipboard.imageInfo(text);
                return { line: l, id: id, text: text, img: img };
            })
            .filter(e => Fuzzy.score(win.query, e.text) > 0)
            .slice(0, 100);
        for (let i = 0; i < Math.min(items.length, 30); i++) {
            if (items[i].img) Clipboard.ensurePreview(items[i].line);
        }
        list.currentIndex = items.length ? 0 : -1;
    }

    function pick(item) {
        if (!item) return;
        Clipboard.copy(item.line);
        ShellState.clipboardOpen = false;
    }

    readonly property int screenWidth: screen?.width ?? 1920
    readonly property int popupLeft: {
        const minX = Theme.popupSide;
        const maxX = Math.max(minX, win.screenWidth - win.implicitWidth - Theme.popupSide);
        if (win.openAnchorX < 0) return maxX;
        const centered = Math.round(win.openAnchorX - win.implicitWidth / 2);
        return Math.max(minX, Math.min(maxX, centered));
    }

    visible: opened
    screen: openScreen
    anchors { top: win.barTop; bottom: !win.barTop; left: true }
    margins { top: Theme.popupTop; bottom: Theme.popupTop; left: win.popupLeft }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "fledge-clipboard"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
    color: "transparent"
    implicitWidth: 380
    implicitHeight: Math.min(header.implicitHeight + searchBox.implicitHeight + Math.max(list.contentHeight, 44) + 40, Math.min(540, (screen?.height ?? 1080) - Theme.popupTop * 2))

    HyprlandFocusGrab { active: win.visible; windows: [win]; onCleared: ShellState.clipboardOpen = false }
    onVisibleChanged: if (visible) {
        search.text = "";
        query = "";
        Clipboard.refresh();
        rebuild();
        search.forceActiveFocus();
    }

    Pill {
        anchors.fill: parent
        radius: Theme.radiusLarge
        color: Theme.panelSolid

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 8

            RowLayout {
                id: header
                Layout.fillWidth: true
                spacing: 8
                Glyph {
                    text: "󰅌  Clipboard"
                    color: Theme.accent
                    font.pixelSize: Theme.fontSize
                }
                Glyph {
                    text: Clipboard.entries.length > 0 ? Clipboard.entries.length : ""
                    color: Theme.muted
                    font.pixelSize: Theme.fontSmall
                }
                Item { Layout.fillWidth: true }
                Glyph {
                    visible: Clipboard.entries.length > 0
                    text: "Clear"
                    color: clearMouse.containsMouse ? Theme.error : Theme.muted
                    font.pixelSize: Theme.fontSmall
                    MouseArea {
                        id: clearMouse
                        anchors.fill: parent
                        anchors.margins: -4
                        hoverEnabled: true
                        onClicked: Clipboard.clear()
                    }
                }
            }

            Rectangle {
                id: searchBox
                Layout.fillWidth: true
                Layout.preferredHeight: 34
                radius: Theme.radius
                color: "transparent"
                border.color: search.activeFocus ? Theme.accent : Theme.surface
                border.width: 1
                TextInput {
                    id: search
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.fg
                    selectionColor: Theme.accent
                    selectedTextColor: Theme.bg
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSmall
                    onTextChanged: { win.query = text; win.rebuild(); }
                    Keys.onEscapePressed: ShellState.clipboardOpen = false
                    Keys.onDownPressed: if (win.items.length) list.currentIndex = Math.min(list.currentIndex + 1, win.items.length - 1)
                    Keys.onUpPressed: if (win.items.length) list.currentIndex = Math.max(list.currentIndex - 1, 0)
                    Keys.onReturnPressed: win.pick(win.items[list.currentIndex])
                    Keys.onEnterPressed: win.pick(win.items[list.currentIndex])
                }
                Glyph {
                    visible: search.text === ""
                    text: "Search this session…"
                    color: Theme.muted
                    font.pixelSize: Theme.fontSmall
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                }
            }

            ListView {
                id: list
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 4
                model: win.items

                delegate: Rectangle {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool isImg: row.modelData.img !== null
                    readonly property string thumbUrl: isImg ? (Clipboard.previews[row.modelData.id] ?? "") : ""
                    width: list.width
                    height: isImg ? 114 : 36
                    radius: Theme.radius
                    color: row.index === list.currentIndex || rowMouse.containsMouse ? Theme.surface : "transparent"

                    Component.onCompleted: if (isImg) Clipboard.ensurePreview(row.modelData.line)

                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: win.pick(row.modelData)
                    }

                    // Image entry: thumbnail + compact metadata caption.
                    RowLayout {
                        visible: row.isImg
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 8
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 4
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: 6
                                color: Theme.bgRaised
                                clip: true
                                Image {
                                    anchors.fill: parent
                                    anchors.margins: 4
                                    visible: row.thumbUrl !== ""
                                    source: row.thumbUrl
                                    fillMode: Image.PreserveAspectFit
                                    asynchronous: true
                                    cache: true
                                }
                                Glyph {
                                    anchors.centerIn: parent
                                    visible: row.thumbUrl === ""
                                    text: "Loading preview…"
                                    color: Theme.muted
                                    font.pixelSize: Theme.fontSmall
                                }
                            }
                            Glyph {
                                text: row.modelData.img ? (row.modelData.img.ext.toUpperCase() + "  " + row.modelData.img.dims.replace("x", "×") + "  ·  " + row.modelData.img.size) : ""
                                color: Theme.muted
                                font.pixelSize: Theme.fontSmall
                            }
                        }
                        Glyph {
                            Layout.alignment: Qt.AlignTop
                            text: "✕"
                            color: delImgMouse.containsMouse ? Theme.error : Theme.muted
                            font.pixelSize: Theme.fontSmall
                            visible: rowMouse.containsMouse || delImgMouse.containsMouse || row.index === list.currentIndex
                            MouseArea {
                                id: delImgMouse
                                anchors.fill: parent
                                anchors.margins: -4
                                hoverEnabled: true
                                onClicked: Clipboard.remove(row.modelData.line)
                            }
                        }
                    }

                    // Text entry: compact single-line row.
                    RowLayout {
                        visible: !row.isImg
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 8
                        spacing: 8
                        Glyph {
                            Layout.fillWidth: true
                            text: row.modelData.text
                            color: Theme.fg
                            font.pixelSize: Theme.fontSmall
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }
                        Glyph {
                            text: "✕"
                            color: delMouse.containsMouse ? Theme.error : Theme.muted
                            font.pixelSize: Theme.fontSmall
                            visible: rowMouse.containsMouse || delMouse.containsMouse || row.index === list.currentIndex
                            MouseArea {
                                id: delMouse
                                anchors.fill: parent
                                anchors.margins: -4
                                hoverEnabled: true
                                onClicked: Clipboard.remove(row.modelData.line)
                            }
                        }
                    }
                }

                Glyph {
                    anchors.centerIn: parent
                    visible: win.items.length === 0
                    text: Clipboard.entries.length === 0 ? "Nothing copied this session" : "No matches"
                    color: Theme.muted
                    font.pixelSize: Theme.fontSmall
                }
            }
        }
    }
}
