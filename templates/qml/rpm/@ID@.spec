Name:       @ID@
Summary:    @NAME@
Version:    0.1
Release:    1
License:    MIT
BuildArch:  noarch
Requires:   sailfishsilica-qt5 >= 0.10.9
Requires:   libsailfishapp-launcher
Requires:   pyotherside-qml-plugin-python3-qt5

%description
@NAME@, a Sailfish OS app (QML user interface, Python backend).

%prep

%build

%install
mkdir -p %{buildroot}%{_datadir}/%{name}
cp -r qml python %{buildroot}%{_datadir}/%{name}/
install -D -m 644 %{name}.desktop %{buildroot}%{_datadir}/applications/%{name}.desktop
for s in 86x86 108x108 128x128 172x172; do
    install -D -m 644 icons/$s/%{name}.png %{buildroot}%{_datadir}/icons/hicolor/$s/apps/%{name}.png
done

%files
%{_datadir}/%{name}
%{_datadir}/applications/%{name}.desktop
%{_datadir}/icons/hicolor/*/apps/%{name}.png
