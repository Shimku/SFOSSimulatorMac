#include <QtQuick>
#include <sailfishapp.h>

// C++ entry point. Add QObject classes here and expose them to QML, e.g.
//   qmlRegisterType<MyModel>("@ID@", 1, 0, "MyModel");
// QML is loaded from /usr/share/@ID@/qml/@ID@.qml.
int main(int argc, char *argv[])
{
    QScopedPointer<QGuiApplication> app(SailfishApp::application(argc, argv));
    QScopedPointer<QQuickView> view(SailfishApp::createView());
    view->setSource(SailfishApp::pathToMainQml());
    view->show();
    return app->exec();
}
