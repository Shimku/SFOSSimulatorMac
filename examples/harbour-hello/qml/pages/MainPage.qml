import QtQuick 2.0
import Sailfish.Silica 1.0

Page {
    allowedOrientations: Orientation.All
    property int taps: 0
    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height
        PullDownMenu {
            MenuItem { text: "Reset"; onClicked: taps = 0 }
        }
        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingLarge
            PageHeader { title: "Hello, London" }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                color: Theme.highlightColor
                font.pixelSize: Theme.fontSizeLarge
                text: "Built natively on Apple Silicon, running on the Sailfish simulator."
            }
            TextField {
                id: nameField
                width: parent.width
                label: "Your name"
                placeholderText: "Type your name"
                EnterKey.onClicked: focus = false
            }
            Label {
                x: Theme.horizontalPageMargin
                visible: nameField.text.length > 0
                text: "Hi " + nameField.text + "!"
                color: Theme.secondaryHighlightColor
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Tapped " + taps + " times"
                onClicked: taps++
            }
        }
    }
}
