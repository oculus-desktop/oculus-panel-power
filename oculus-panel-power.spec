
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
BuildRequires:  pkgconfig(granite-9)
BuildRequires:  pkgconfig(oculusdevices-1)
BuildRequires:  pkgconfig(gtk4)
BuildRequires:  pkgconfig(libgtop-2.0)
BuildRequires:  pkgconfig(libudev)
BuildRequires:  pkgconfig(orbylispanel)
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
# Left to the repository's CI: its one test waits for key events a build root does not deliver

%files -f com.oculusdesktop.panel.power.lang
%license COPYING
%{_libdir}/orbylispanel/
%{_datadir}/glib-2.0/schemas/com.oculusdesktop.panel.power.gschema.xml
%{_metainfodir}/com.oculusdesktop.panel.power.metainfo.xml

%changelog
%autochangelog
