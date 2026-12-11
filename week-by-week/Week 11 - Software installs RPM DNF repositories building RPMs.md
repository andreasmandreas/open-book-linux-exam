# Week 11 — Software installs: RPM, DNF, repositories, building RPMs

RPM installs and queries individual package files; DNF sits on top and resolves dependencies from repositories, keeps a reversible transaction history and handles modules and locks.

## Package formats

| Format | Distros | Tools |
| --- | --- | --- |
| RPM | RHEL, Rocky, Fedora, Alma | `rpm` + `dnf` (yum is a symlink) |
| DEB | Debian, Ubuntu | `dpkg` + `apt` |
| APK | Alpine | `apk` |
| pkg | Arch | `pacman` |

Flatpak, Snap and AppImage bundle their dependencies (portable, versioned, sandboxed for Flatpak/Snap) at the cost of duplication; classic package managers share one copy of each library.

## What an RPM contains

- Payload files (programs in `/usr`, config in `/etc`, docs in `/usr/share/doc`), metadata (name, version, release, arch, summary, license, dependencies, changelog), GPG signature and digests, and scriptlets (pre/post install/remove) that run as root.
- Name: `httpd-2.4.57-1.el9.x86_64.rpm` = name-version-release.distro.arch. Release is bumped by the packager; version by upstream.
- Target architecture: `x86_64`, `aarch64`, `i686`… `noarch` = architecture-independent (scripts, configs, docs), so the homework's Bash script package is noarch.
- Usually one version installed at a time; the kernel allows several so you can boot the old one if the new fails.
- Installing needs root (writes system paths, runs scriptlets as root); querying does not. User-level tools (pip `--user`, Flatpak user installs) write to the home directory.

## rpm queries

| Command | Shows |
| --- | --- |
| `rpm -qa` | all installed packages |
| `rpm -q httpd` | installed version |
| `rpm -qi httpd` / `-qip file.rpm` | metadata (`-p` = query a package file) |
| `rpm -ql httpd` / `-qpl file.rpm` | file list |
| `rpm -qf /usr/bin/bash` | which package owns a file |
| `rpm -q --requires` / `--provides` | dependencies / capabilities |
| `rpm -q --scripts` | scriptlets |
| `rpm -q --configfiles` / `--dump` | config files / per-file metadata |
| `rpm -K file.rpm` | signature and digest check |
| `rpm -V bash` | compare installed files with RPM database (size, digest, mode, owner, mtime); no output = no difference |

- `rpm -V` differences are not always corruption: edited config files are expected to differ.
- A valid signature proves which trusted key signed it and that it was not altered, not that the publisher is trustworthy. Import keys with `rpm --import /etc/pki/rpm-gpg/RPM-GPG-KEY-...`.
- Unpack without installing: `rpm2cpio pkg.rpm | cpio -idmv --no-absolute-filenames`. `readelf -d binary` shows ELF `NEEDED` shared libraries, which should match the package's `Requires` (e.g. a missing `libqrencode.so.4`).
- `rpm -i` (install), `rpm -Uvh` (upgrade/install), `rpm -e` (erase): rpm checks dependencies and refuses if they are missing, but never downloads them. `dnf install ./pkg.rpm` resolves and pulls them from repos.

## Dependency types

| Type | Example | RPM tag |
| --- | --- | --- |
| Build tools | gcc, make, pkg-config | BuildRequires |
| Compile-time | headers like `openssl/crypto.h` | BuildRequires |
| Link-time | `libcrypto.so` / `.a` | BuildRequires |
| Runtime | `libcrypto.so.3` | Requires |

Weak dependencies (Recommends/Suggests) add optional functionality.

## DNF

| Command | Effect |
| --- | --- |
| `dnf search all 'text'`, `dnf list 'http*'`, `dnf info pkg` | find software |
| `dnf provides '*/COMMAND'` (= `whatprovides`) | which package ships a file |
| `dnf install pkg` / `dnf remove pkg` | install with deps / remove pkg and everything that depends on it |
| `dnf upgrade` (`update` alias) | upgrade installed packages |
| `dnf makecache --refresh` | refresh metadata only (like `apt update`) |
| `dnf list --showduplicates httpd` | versions available |
| `dnf reinstall pkg` | restore packaged files (`%config(noreplace)` keeps edited configs) |
| `dnf autoremove`, `dnf check` | remove unused deps / check dependency consistency |
| `dnf group list`, `dnf group install "Development Tools"` | package groups |
| `dnf history`, `history info ID`, `history undo ID` | transactions; undo reverses package operations |

- `dnf history undo` is not a filesystem snapshot; it needs the old package versions still available. Logs: `/var/log/dnf.rpm.log`.
- With `keepcache=False` (default, `/etc/dnf/dnf.conf`) downloaded RPMs are deleted after install, so offline you normally cannot reinstall a removed package. Keep it with `keepcache=True` or `dnf download pkg` beforehand.
- `uname -r` shows the running kernel; a reboot is usually needed only for a new kernel.

## Repositories

- A repository is a collection of packages plus metadata (`repodata/`). Definitions in `/etc/yum.repos.d/*.repo`: `[id]`, `name`, `baseurl`/`mirrorlist`, `enabled=1`, `gpgcheck=1`, `gpgkey=`, `metadata_expire=`, `skip_if_unavailable=`.
- `dnf repolist --all`, `dnf config-manager --add-repo URL`, `--set-enabled crb`, `dnf install epel-release` (EPEL = Extra Packages for Enterprise Linux; CRB supplies its build deps). `dnf --enablerepo=epel install htop` enables a repo for one transaction only (e.g. pulling one tool without exposing every update to a third-party repo).
- Rocky 9 main repos: BaseOS (core OS) and AppStream (applications, modules).

## Modules, streams, profiles

- A module has streams (parallel versions, e.g. nodejs 18/20/22/24, updated independently). A profile is a package set for a use case (`common` = nodejs + npm, `minimal` = nodejs, `development`).
- `dnf module list nodejs`, `dnf module info --profile nodejs:22`, `dnf module enable nodejs:22` (select only), `dnf module install nodejs:22/common` (enable + install profile), `dnf module switch-to nodejs:24/common`.

## Version locks

`dnf install python3-dnf-plugin-versionlock`, then `dnf versionlock add|list|delete httpd` (entries in `/etc/dnf/plugins/versionlock.list`). Keeps a legacy app on a known version, but delays security fixes and can block dependency upgrades.

## Building an RPM (homework)

- Build as an unprivileged user: a buggy spec cannot damage the system and nothing is accidentally installed into real paths.
- `dnf install rpmdevtools rpm-build`, `rpmdev-setuptree` (creates `~/rpmbuild/{SOURCES,SPECS,BUILD,RPMS,SRPMS}`), put the tarball in `SOURCES`, write `SPECS/name.spec` (`rpmdev-newspec`), `rpmbuild -ba SPECS/name.spec`.
- Spec essentials: `Name`, `Version`, `Release`, `BuildArch: noarch`, `Requires:` (runtime), `BuildRequires:`, `%install` copying files into `%{buildroot}`, `%files` with `%attr(0755,root,root)` and `%config(noreplace) /etc/...` (keeps the user's edited config on upgrade), `%systemd_post`/`%systemd_preun` macros.
- Installing a unit file does not enable or start it: RHEL's preset policy decides; enabling services by default could expose network services the admin has not configured.
