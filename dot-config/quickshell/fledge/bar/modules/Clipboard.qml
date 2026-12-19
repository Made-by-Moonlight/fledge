import Quickshell
import QtQuick
import "../../theme"
import "../../services"
import "../../components"

// Session clipboard history toggle in the bar; clicking opens ClipboardPopup.
Glyph {
    text: "󰅌"
    color: ShellState.clipboardOpen ? Theme.accent : Theme.fg
    font.pixelSize: Theme.barFontLarge
    MouseArea {
        anchors.fill: parent
        anchors.margins: -6
        onClicked: ShellState.toggleClipboard(QsWindow.window?.screen)
    }
}
