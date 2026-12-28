
Name:           oculus-panel-power
Version:        27.0
Release:        %autorelease -b 13
Summary:        Power indicator for the panel
License:        GPL-2.0-or-later AND GPL-3.0-or-later
URL:            https://github.com/oculus-desktop/oculus-panel-power
# This spec lives in the source repository; the archive is "git archive" of the released commit
Source0:        %{name}-%{version}.tar.gz

BuildRequires:  meson
BuildRequires:  gcc
BuildRequires:  vala
BuildRequires:  gettext
BuildRequires:  desktop-file-utils
BuildRequires:  libappstream-glib
BuildRequires:  sassc
BuildRequires:  git
BuildRequires:  pkgconfig(glib-2.0)
BuildRequires:  pkgconfig(gobject-2.0)
BuildRequires:  pkgconfig(granite-7)
BuildRequires:  pkgconfig(oculusdevices-1)
BuildRequires:  pkgconfig(gtk4)
BuildRequires:  pkgconfig(libgtop-2.0)
BuildRequires:  pkgconfig(libudev)
BuildRequires:  pkgconfig(wingpanel-9)
BuildRequires:  dbus-daemon
BuildRequires:  xorg-x11-server-Xvfb

%description
The panel indicator that shows the battery and what is using it.

It originated at elementary OS (https://github.com/elementary/panel-power) and
is now maintained by Oculus Desktop.

%prep
%autosetup

%build
%meson 
%meson_build

%install
%meson_install
%find_lang com.oculusdesktop.panel.power

%check
# as the repositories' CI runs them: a virtual X display, no accessibility bus, software rendering
export LANG=C.UTF-8 NO_AT_BRIDGE=1 GTK_A11Y=none GSK_RENDERER=cairo GSETTINGS_BACKEND=memory GDK_BACKEND=x11
export XDG_RUNTIME_DIR="$(mktemp -d)"
xvfb-run -a -s '-screen 0 1280x800x24' dbus-run-session -- meson test -C %{_vpath_builddir} --print-errorlogs --timeout-multiplier 3

%files -f com.oculusdesktop.panel.power.lang
%license COPYING
%{_libdir}/wingpanel-9/
%{_datadir}/glib-2.0/schemas/com.oculusdesktop.panel.power.gschema.xml
%{_metainfodir}/com.oculusdesktop.panel.power.metainfo.xml

%changelog
%autochangelog
