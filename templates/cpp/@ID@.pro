TARGET = @ID@
CONFIG += sailfishapp
SOURCES += src/main.cpp
DISTFILES += $$files(qml/*.qml, true) $$files(python/*.py, true) rpm/@ID@.spec @ID@.desktop
SAILFISHAPP_ICONS = 86x86 108x108 128x128 172x172

python.files = python
python.path = /usr/share/$${TARGET}
INSTALLS += python
