import QtQuick 2.6
import Sailfish.Silica 1.0

Page {
    id: page
    allowedOrientations: Orientation.All

    property string greeting: ""
    property int taps: 0

    function greet() {
        page.taps++
        // Python does the work; the callback gets its return value
        app.py.call("app.greet", [nameField.text, page.taps], function (result) {
            page.greeting = result
        })
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        PullDownMenu {
            MenuItem {
                text: "About"
                onClicked: pageStack.push(Qt.resolvedUrl("AboutPage.qml"))
            }
            MenuItem {
                text: "Reset"
                onClicked: { page.taps = 0; page.greeting = "" }
            }
        }

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingLarge

            PageHeader { title: "@NAME@" }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                color: Theme.highlightColor
                font.pixelSize: Theme.fontSizeLarge
                text: "Hello from Sailfish OS"
            }

            TextField {
                id: nameField
                width: parent.width
                label: "Your name"
                placeholderText: "Type your name"
                EnterKey.iconSource: "image://theme/icon-m-enter-accept"
                EnterKey.onClicked: page.greet()
            }

            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Greet me"
                enabled: app.py.ready
                onClicked: page.greet()
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                wrapMode: Text.Wrap
                visible: page.greeting.length > 0
                text: page.greeting
                color: Theme.secondaryHighlightColor
            }
        }

        VerticalScrollDecorator { }
    }
}
