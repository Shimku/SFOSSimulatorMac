// sfsim-clipboard: puts text from the Mac on the phone's clipboard (sfsim paste, Edit > Paste).
// A background Wayland client may set the clipboard, but Lipstick only shows the current
// clipboard to the keyboard and the app in front, so reading goes through the Inspector.
import QtQuick 2.0
import Sailfish.Silica 1.0
import Nemo.DBus 2.0

Item {
    DBusAdaptor {
        service: "org.sailfishsim.Clipboard"
        path: "/"
        iface: "org.sailfishsim.Clipboard"
        xml: '<interface name="org.sailfishsim.Clipboard">' +
             '<method name="setText"><arg type="s" direction="in"/></method>' +
             '<method name="getText"><arg type="s" direction="out"/></method></interface>'
        function setText(t) { Clipboard.text = t }
        // only what this service set itself
        function getText() { return Clipboard.text }
    }
}
