import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../services"
import "../../components"

// Bar layout, launcher and notifications. All read live by the shell, so no apply.
Flickable {
    id: page
    contentHeight: col.implicitHeight; clip: true
    readonly property var allModules: ["workspaces", "title", "clock", "media", "tray", "updates", "clipboard", "glyphs", "cog"]
    readonly property var sides: [["left", "Left section"], ["centre", "Centre section"], ["right", "Right section"]]
    function list(side) { return side === "left" ? Settings.barLeft : side === "centre" ? Settings.barCentre : Settings.barRight; }
    function save(side, mods) { Settings.set([[".bar." + side, mods]], false); }
    function setHeight(h) { if (h !== Settings.barHeight) Settings.set([[".bar.height", h]], false); }
    function labelFor(mod) { return mod === "cog" ? "cog (quick settings)" : mod; }

    // Drag-and-drop state across and within bar sections.
    property string dragMod: ""
    property string dragFromSide: ""
    property int dragFromIndex: -1
    property string dropSide: ""
    property int dropIndex: -1
    property real ghostX: 0
    property real ghostY: 0
    property real markerX: 0
    property real markerY: 0
    property bool markerVisible: false
    property var sectionAreas: ({})
    property var sectionFlows: ({})

    function registerSection(side, area, flow) {
        const areas = Object.assign({}, sectionAreas);
        areas[side] = area;
        sectionAreas = areas;
        const flows = Object.assign({}, sectionFlows);
        flows[side] = flow;
        sectionFlows = flows;
    }

    function chipsIn(side) {
        const flow = sectionFlows[side];
        if (!flow) return [];
        const out = [];
        for (let i = 0; i < flow.children.length; i++) {
            const c = flow.children[i];
            if (c && c.isChip && c.visible) out.push(c);
        }
        out.sort((a, b) => a.chipIndex - b.chipIndex);
        return out;
    }

    function updateDropTarget(cx, cy) {
        let bestSide = "";
        let bestDist = Infinity;
        for (let i = 0; i < sides.length; i++) {
            const s = sides[i][0];
            const area = sectionAreas[s];
            if (!area) continue;
            const tl = area.mapToItem(col, 0, 0);
            const top = tl.y;
            const bot = tl.y + area.height;
            if (cy >= top && cy <= bot) { bestSide = s; break; }
            const dist = Math.min(Math.abs(cy - top), Math.abs(cy - bot));
            if (dist < bestDist) { bestDist = dist; bestSide = s; }
        }
        if (!bestSide) { markerVisible = false; return; }

        const area = sectionAreas[bestSide];
        const allChips = chipsIn(bestSide);
        const targetChips = allChips.filter(c => !(bestSide === dragFromSide && c.chipIndex === dragFromIndex));

        let idx = targetChips.length;
        for (let i = 0; i < targetChips.length; i++) {
            const c = targetChips[i];
            const tl = c.mapToItem(col, 0, 0);
            const midY = tl.y + c.height / 2;
            const midX = tl.x + c.width / 2;
            if (cy < tl.y - 2 || (cy >= tl.y - 2 && cy <= tl.y + c.height + 2 && cx < midX)) {
                idx = i;
                break;
            }
            // If cursor is on an earlier row than remaining chips, stop here.
            if (midY > cy + c.height / 2) {
                idx = i;
                break;
            }
        }

        dropSide = bestSide;
        dropIndex = idx;

        // Position the vertical insertion bar in col coordinates.
        if (targetChips.length === 0) {
            const at = area.mapToItem(col, 6, 6);
            markerX = at.x;
            markerY = at.y;
        } else if (idx < targetChips.length) {
            const c = targetChips[idx];
            const tl = c.mapToItem(col, 0, 0);
            markerX = tl.x - 4;
            markerY = tl.y + 2;
        } else {
            const last = targetChips[targetChips.length - 1];
            const tr = last.mapToItem(col, last.width, 0);
            markerX = tr.x + 2;
            markerY = tr.y + 2;
        }
        markerVisible = true;
    }

    function commitDrop() {
        const mod = dragMod;
        const fromSide = dragFromSide;
        const fromIdx = dragFromIndex;
        const toSide = dropSide;
        const toIdx = dropIndex;

        dragMod = "";
        dragFromSide = "";
        dragFromIndex = -1;
        dropSide = "";
        dropIndex = -1;
        markerVisible = false;
        page.interactive = true;

        if (!mod || !fromSide || !toSide || fromIdx < 0 || toIdx < 0) return;
        const fromList = list(fromSide).slice();
        if (fromIdx >= fromList.length) return;
        const removed = fromList.splice(fromIdx, 1)[0];
        if (removed !== mod) return;

        if (fromSide === toSide) {
            const clamped = Math.max(0, Math.min(toIdx, fromList.length));
            if (clamped === fromIdx) return;
            fromList.splice(clamped, 0, mod);
            Settings.set([[".bar." + fromSide, fromList]], false);
        } else {
            const destList = list(toSide).slice();
            const clamped = Math.max(0, Math.min(toIdx, destList.length));
            destList.splice(clamped, 0, mod);
            Settings.set([[".bar." + fromSide, fromList], [".bar." + toSide, destList]], false);
        }
    }

    function cancelDrag() {
        dragMod = "";
        dragFromSide = "";
        dragFromIndex = -1;
        dropSide = "";
        dropIndex = -1;
        markerVisible = false;
        page.interactive = true;
    }

    readonly property var unused: allModules.filter(m => ![...Settings.barLeft, ...Settings.barCentre, ...Settings.barRight].includes(m))

    Item {
        id: col
        width: page.width
        implicitHeight: layout.implicitHeight
        height: implicitHeight

        ColumnLayout {
            id: layout
            width: parent.width; spacing: 14

            Glyph {
                text: "Drag modules to reorder or move between sections"
                color: Theme.muted
                font.pixelSize: Theme.fontSmall
            }

            Repeater {
                model: page.sides
                delegate: Column {
                    id: sec
                    required property var modelData
                    readonly property string side: sec.modelData[0]
                    readonly property bool isDropTarget: page.dragMod !== "" && page.dropSide === sec.side
                    Layout.fillWidth: true
                    spacing: 6
                    Glyph { text: sec.modelData[1]; color: Theme.muted; font.pixelSize: Theme.fontSmall }

                    Rectangle {
                        id: dropArea
                        width: sec.width
                        implicitHeight: Math.max(flow.implicitHeight + 12, 42)
                        radius: Theme.radius
                        color: sec.isDropTarget ? Theme.accentSoft : "transparent"
                        border.color: sec.isDropTarget ? Theme.accent : Theme.surface
                        border.width: 1

                        Component.onCompleted: page.registerSection(sec.side, dropArea, flow)

                        Flow {
                            id: flow
                            anchors.fill: parent
                            anchors.margins: 6
                            spacing: 6

                            Repeater {
                                model: page.list(sec.side)
                                delegate: Pill {
                                    id: chip
                                    required property string modelData
                                    required property int index
                                    readonly property bool isChip: true
                                    readonly property int chipIndex: index
                                    readonly property string side: sec.side
                                    readonly property bool beingDragged: page.dragMod === chip.modelData && page.dragFromSide === chip.side && page.dragFromIndex === chip.index
                                    color: Theme.surface
                                    height: 30
                                    width: r.implicitWidth + 16
                                    opacity: beingDragged ? 0.3 : 1.0

                                    Row {
                                        id: r
                                        anchors.centerIn: parent
                                        spacing: 6
                                        Glyph {
                                            text: "⠿"
                                            color: Theme.muted
                                            font.pixelSize: Theme.fontSmall
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        Glyph {
                                            text: page.labelFor(chip.modelData)
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        Glyph {
                                            text: "✕"
                                            color: rmMouse.containsMouse ? Theme.error : Theme.muted
                                            anchors.verticalCenter: parent.verticalCenter
                                            z: 2
                                            MouseArea {
                                                id: rmMouse
                                                anchors.fill: parent
                                                anchors.margins: -4
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    const l = page.list(chip.side).slice();
                                                    l.splice(chip.index, 1);
                                                    page.save(chip.side, l);
                                                }
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: dragArea
                                        anchors.fill: parent
                                        anchors.rightMargin: 24
                                        hoverEnabled: true
                                        cursorShape: page.dragMod !== "" ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                        onPressed: mouse => {
                                            const pt = mapToItem(col, mouse.x, mouse.y);
                                            page.interactive = false;
                                            page.dragMod = chip.modelData;
                                            page.dragFromSide = chip.side;
                                            page.dragFromIndex = chip.index;
                                            page.ghostX = pt.x - chip.width / 2;
                                            page.ghostY = pt.y - chip.height / 2;
                                            page.updateDropTarget(pt.x, pt.y);
                                        }
                                        onPositionChanged: mouse => {
                                            if (page.dragMod === "") return;
                                            const pt = mapToItem(col, mouse.x, mouse.y);
                                            page.ghostX = pt.x - chip.width / 2;
                                            page.ghostY = pt.y - chip.height / 2;
                                            page.updateDropTarget(pt.x, pt.y);
                                        }
                                        onReleased: page.commitDrop()
                                        onCanceled: page.cancelDrag()
                                    }
                                }
                            }
                        }

                        Glyph {
                            anchors.centerIn: parent
                            visible: page.list(sec.side).length === 0
                            text: sec.isDropTarget ? "Drop here" : "Empty"
                            color: sec.isDropTarget ? Theme.accent : Theme.muted
                            font.pixelSize: Theme.fontSmall
                        }
                    }
                }
            }
            Column {
                spacing: 6; visible: page.unused.length > 0
                Glyph { text: "Add to the right section"; color: Theme.muted; font.pixelSize: Theme.fontSmall }
                Flow { width: layout.width; spacing: 6
                    Repeater { model: page.unused
                        delegate: Button { required property string modelData; text: "+ " + modelData; onClicked: page.save("right", [...Settings.barRight, modelData]) } } }
            }
            Column {
                spacing: 6
                Glyph { text: "Status glyphs"; color: Theme.muted; font.pixelSize: Theme.fontSmall }
                Flow {
                    width: layout.width; spacing: 20
                    Repeater {
                        model: [["network", "Network"], ["bluetooth", "Bluetooth"], ["volume", "Volume"], ["battery", "Battery"]]
                        delegate: Toggle {
                            required property var modelData
                            label: modelData[1]; checked: Settings.barGlyphs.includes(modelData[0])
                            onToggled: c => Settings.set([[".bar.glyphs", c ? [...Settings.barGlyphs, modelData[0]] : Settings.barGlyphs.filter(g => g !== modelData[0])]], false)
                        }
                    }
                }
            }
            Flow {
                Layout.fillWidth: true; spacing: 24
                Choice { label: "Bar position"; value: Settings.barPosition; options: [["top", "Top"], ["bottom", "Bottom"]]
                         onPicked: v => Settings.set([[".bar.position", v]], false) }
                Choice { label: "Clock format (click the clock to cycle)"; value: Settings.clockFormat
                         readonly property var now: new Date()
                         options: [[0, Qt.formatDateTime(now, "HH:mm  ddd d MMM").toLowerCase()], [1, Qt.formatDateTime(now, "HH:mm")],
                                   [2, Qt.formatDateTime(now, "HH:mm:ss  dddd d MMMM yyyy").toLowerCase()], [3, Qt.formatDateTime(now, "hh:mm ap  ddd d MMM").toLowerCase()]]
                         onPicked: v => Settings.set([[".bar.clockFormat", v]], false) }
                Choice { label: "Launcher position"; value: Settings.launcherPosition; options: [["centre", "Centre"], ["anchored", "Under the bar's left section"]]
                         onPicked: v => Settings.set([[".launcher.position", v]], false) }
                Choice { label: "Notifications"; value: Settings.notifCorner
                         options: [["top-right", "Top right"], ["top-left", "Top left"], ["bottom-right", "Bottom right"], ["bottom-left", "Bottom left"]]
                         onPicked: v => Settings.set([[".notifications.corner", v]], false) }
                Column {
                    spacing: 6
                    Glyph { text: "Bar height"; color: Theme.muted; font.pixelSize: Theme.fontSmall }
                    Row {
                        spacing: 12
                        Slider {
                            width: 200; anchors.verticalCenter: parent.verticalCenter
                            value: (Settings.barHeight - 20) / 28
                            onMoved: v => page.setHeight(Math.round(20 + v * 28))
                            onStepped: d => page.setHeight(Math.max(20, Math.min(48, Settings.barHeight + d)))
                        }
                        Glyph { text: Settings.barHeight + " px"; anchors.verticalCenter: parent.verticalCenter }
                    }
                }
                Stepper { label: "Notification timeout"; value: Settings.notifTimeout / 1000; from: 1; to: 60; suffix: " s"
                          onChanged: v => Settings.set([[".notifications.timeoutMs", Math.round(v * 1000)]], false) }
            }
        }

        // Insertion bar showing where the dragged chip will land.
        Rectangle {
            visible: page.markerVisible
            x: page.markerX
            y: page.markerY
            width: 3
            height: 26
            radius: 2
            color: Theme.accent
            z: 90
        }

        // Floating ghost chip following the cursor during drag.
        Pill {
            visible: page.dragMod !== ""
            x: page.ghostX
            y: page.ghostY
            height: 30
            width: ghostRow.implicitWidth + 16
            color: Theme.bgRaised
            border.color: Theme.accent
            border.width: 1
            opacity: 0.92
            z: 100
            Row {
                id: ghostRow
                anchors.centerIn: parent
                spacing: 6
                Glyph { text: "⠿"; color: Theme.accent; font.pixelSize: Theme.fontSmall; anchors.verticalCenter: parent.verticalCenter }
                Glyph { text: page.labelFor(page.dragMod); anchors.verticalCenter: parent.verticalCenter }
            }
        }
    }
}
