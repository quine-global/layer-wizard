# Built by quine-global/app-build (kind flutter) from Flutter's release bundle; not
# a from-source spec (no %prep/%build).
%global debug_package %{nil}
# The bundle's own libraries (libflutter_linux_gtk.so, plugins) are private,
# and the executable links them from its own lib/, so no automatic
# dependencies from the bundle: the Requires below are what it needs from the
# system (the image build checks every library resolves).
%global __provides_exclude_from ^%{_libexecdir}/%{name}/.*$
%global __requires_exclude_from ^%{_libexecdir}/%{name}/.*$

Name:           layer-wizard
Version:        %{version_}
Release:        %{release_}%{?dist}
Summary:        Layer an RPM onto a bootc system, with a guided reboot and rollback
License:        Apache-2.0
URL:            https://forge.in.quineglobal.com/quine-global/layer-wizard
ExclusiveArch:  x86_64 aarch64

Requires:       gtk3
Requires:       polkit
Requires:       rpm-ostree
Requires:       bootc
Requires:       sqlite-libs
# For adding a flask: `git clone` of a recipes repo (see lib/recipes/).
Requires:       git-core
# dnf repo info --json, to check Quine's repo before a .qsi install.
Requires:       dnf5

%description
A GUI wizard for permanently layering an RPM package onto an image-based
(bootc) system with rpm-ostree install, then rebooting into it and offering a
one-click rollback if the result looks wrong. Ships with a small built-in
catalog of ready-made recipes (see recipes/), and can pull in more from a
"flask" -- a git repo of recipes, the same shape as a Homebrew tap.

%install
# %%license is read from the build directory, not the checkout.
cp -p %{srcdir}/LICENSE .
mkdir -p %{buildroot}%{_libexecdir}/%{name} %{buildroot}%{_bindir}
cp -a %{bundle}/. %{buildroot}%{_libexecdir}/%{name}/
ln -s ../libexec/%{name}/layer_wizard %{buildroot}%{_bindir}/%{name}
mkdir -p %{buildroot}%{_datadir}/%{name}/recipes
cp -a %{srcdir}/recipes/. %{buildroot}%{_datadir}/%{name}/recipes/
# Quine Linux's RPM repo and its keys, which a .qsi install puts in
# /etc/yum.repos.d/ and /etc/pki/rpm-gpg/ if they aren't there (lib/quine_repo.dart).
mkdir -p %{buildroot}%{_datadir}/%{name}/quine-repo
install -m644 -t %{buildroot}%{_datadir}/%{name}/quine-repo %{srcdir}/packaging/quine-repo/*
mkdir -p %{buildroot}%{_datadir}/applications
cat > %{buildroot}%{_datadir}/applications/com.ironmagma.layer_wizard.desktop <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Layer Wizard
Comment=Permanently add a package to the system, with rollback
Exec=layer-wizard %f
MimeType=application/x-quine-software-installer;
Icon=system-software-install
Categories=System;PackageManager;
StartupWMClass=com.ironmagma.layer_wizard
DESKTOP
desktop-file-validate %{buildroot}%{_datadir}/applications/com.ironmagma.layer_wizard.desktop
# .qsi files open in layer-wizard. shared-mime-info's and
# desktop-file-utils' file triggers rebuild the MIME and desktop caches.
install -Dm644 %{srcdir}/packaging/layer-wizard-mime.xml %{buildroot}%{_datadir}/mime/packages/layer-wizard.xml

%files
%license LICENSE
%{_libexecdir}/%{name}
%{_bindir}/%{name}
%{_datadir}/%{name}/recipes
%{_datadir}/%{name}/quine-repo
%{_datadir}/applications/com.ironmagma.layer_wizard.desktop
%{_datadir}/mime/packages/layer-wizard.xml
