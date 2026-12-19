import Quickshell
import QtQuick
import "../../theme"
import "../../services"
import "../../components"

// Session clipboard history toggle in the bar; clicking opens ClipboardPopup.
Glyph {
    id: glyph
    text: "󰅌"
    color: ShellState.clipboardOpen ? Theme.accent : Theme.fg
    font.pixelSize: Theme.barFontLarge
    MouseArea {
        anchors.fill: parent
        anchors.margins: -6
        onClicked: {
            // Bar PanelWindow spans the full screen width, so mapping to null gives screen X.
            const centerX = glyph.mapToItem(null, glyph.width / 2, 0).x;
            ShellState.toggleClipboard(QsWindow.window?.screen, centerX);
        }
    }
}
