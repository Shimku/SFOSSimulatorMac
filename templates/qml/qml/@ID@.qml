import QtQuick 2.6
import Sailfish.Silica 1.0
import io.thp.pyotherside 1.5
import "pages"
import "sfsim"

ApplicationWindow {
    id: app

    // Python backend (python/app.py). Call it with app.py.call(...) from any page.
    property alias py: python

    initialPage: Component { MainPage { } }
    cover: Qt.resolvedUrl("cover/CoverPage.qml")
    allowedOrientations: defaultAllowedOrientations

    Python {
        id: python
        property bool ready: false

        Component.onCompleted: {
            addImportPath(Qt.resolvedUrl("../python"))
            importModule("app", function () { ready = true })
        }
        onError: console.error("python error: " + traceback)
        onReceived: console.log("python says: " + data)
    }

    // lets sfsim and AI tools read what is on screen (simulator only; idle on phones)
    Inspector { }
}
