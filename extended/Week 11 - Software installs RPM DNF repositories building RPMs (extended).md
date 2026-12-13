# Week 11 (extended): Software installs: RPM, DNF, repositories, building RPMs

On RHEL, software comes as **RPM packages**. `rpm` installs, removes and queries individual packages and keeps the database of what's installed. `dnf` sits on top: it finds packages in **repositories**, resolves dependencies, and records every change as a reversible **transaction**.

Short version: [week-by-week/Week 11](../week-by-week/Week%2011%20-%20Software%20installs%20RPM%20DNF%20repositories%20building%20RPMs.md)

---

## 1. Package formats and why packages exist

| Format | Distributions | Low-level tool | High-level tool |
| --- | --- | --- | --- |
| RPM | RHEL, Rocky, Alma, Fedora, SUSE | `rpm` | `dnf` (`yum` is a link to it) |
| DEB | Debian, Ubuntu | `dpkg` | `apt` |
| APK | Alpine | — | `apk` |
| pkg.tar | Arch | — | `pacman` |

A package manager gives you: one shared copy of each library, automatic dependency handling, clean uninstall (it knows every file it installed), verification, signed updates from a trusted source, and an inventory of installed software.

**Flatpak, Snap, AppImage** bundle an app with its dependencies: portable across distributions and isolated (Flatpak/Snap sandboxing), but larger, with duplicated libraries that each app must update itself.

---

## 2. What's inside an RPM

- **Payload**: the files to install (programs in `/usr/bin`, libraries in `/usr/lib64`, config in `/etc`, docs in `/usr/share/doc`, unit files in `/usr/lib/systemd/system`).
- **Metadata**: name, version, release, architecture, summary, license, URL, changelog, and dependency information (`Requires`, `Provides`, `Conflicts`, `Recommends`…).
- **Signature and digests**: GPG signature from the packager plus checksums.
- **Scriptlets**: shell snippets run **as root** at install/remove (`%pre`, `%post`, `%preun`, `%postun`), e.g. to create a user or reload systemd.

### Naming

```text
httpd-2.4.57-5.el9.x86_64.rpm
name   version  release.dist  arch
```

- **version** = upstream software version; **release** = packaging revision, bumped by the packager (`.el9` = built for RHEL 9).
- **arch**: `x86_64`, `aarch64`, `i686`, `ppc64le`, `s390x`, or **`noarch`** for architecture-independent content (scripts, configs, docs, Python code).
- Normally one version per package is installed. Exception: the **kernel**, where several versions coexist so you can boot the previous one if a new kernel fails (`installonly_limit=3` in `dnf.conf`).

Installing needs root (writes system paths, runs scriptlets as root). Querying doesn't. User-level installs (`pip install --user`, Flatpak per-user) write only into the home directory.

---

## 3. Querying with rpm

`-q` = query. Add `-p` to query a **package file** instead of the installed database.

| Command | Shows |
| --- | --- |
| `rpm -qa` | all installed packages (`\| grep name` to filter) |
| `rpm -q httpd` | installed version, or "not installed" |
| `rpm -qi httpd` | info: version, vendor, build date, summary, description |
| `rpm -ql httpd` | every file of the package |
| `rpm -qc httpd` / `-qd` | config files / docs only |
| `rpm -qf /usr/bin/ssh` | **which package owns this file** |
| `rpm -qR httpd` (= `--requires`) | dependencies |
| `rpm -q --provides httpd` | capabilities it provides |
| `rpm -q --whatrequires httpd` | installed packages that depend on it |
| `rpm -q --scripts httpd` | scriptlets |
| `rpm -q --changelog httpd \| head` | packaging changelog |
| `rpm -qip x.rpm`, `-qlp`, `-qpR`, `-qp --scripts` | the same for a package **file** |
| `rpm -K x.rpm` | check signature and digests of a file |

`rpm -D` is **not** "dependencies": it's `--define` (an RPM macro). Use `-R`.

### Verifying installed files: `rpm -V`

`rpm -V pkg` compares installed files with the database. No output = unchanged.

```text
S.5....T.  c /etc/chrony.conf
```

| Position | Letter | Meaning |
| --- | --- | --- |
| 1 | S | size differs |
| 2 | M | mode (permissions/type) differs |
| 3 | 5 | content checksum differs |
| 4 | D | device number |
| 5 | L | symlink target |
| 6 | U / 7 G | user / group owner |
| 8 | T | modification time |
| 9 | P | capabilities |

`.` = OK, `?` = couldn't check (run as root). After the columns: `c` = config file, `d` doc, `g` ghost; `missing` = file deleted.

How to judge it: a changed **config file** (`c`) is usually just an admin's edit. A changed **binary or library** (`5` or `M` without `c`) means corruption or tampering. Fix with `sudo dnf reinstall pkg`.

### Inspecting without installing

```bash
dnf download htop                           # into the current dir (dnf-plugins-core)
rpm -qpi htop-*.rpm; rpm -qpl htop-*.rpm; rpm -qp --scripts htop-*.rpm
rpm2cpio htop-*.rpm | cpio -idmv --no-absolute-filenames   # unpack into ./usr/...
readelf -d ./usr/bin/htop | grep NEEDED     # shared libraries the binary needs
```

The `NEEDED` libraries should correspond to the package's `Requires` (e.g. `libqrencode.so.4()(64bit)`), which is a good way to understand a "missing library" error.

### Signatures

```bash
sudo rpm --import /etc/pki/rpm-gpg/RPM-GPG-KEY-Rocky-9
rpm -K package.rpm           # digests SIGNATURES OK
rpm -qa gpg-pubkey*          # imported keys
```

A valid signature proves **who** signed it (a key you trust) and that it wasn't modified. It doesn't prove the software is safe or well-intentioned.

### Installing with rpm (rarely the right choice)

`rpm -ivh x.rpm` (install), `rpm -Uvh x.rpm` (upgrade or install), `rpm -e name` (erase). rpm **checks** dependencies and refuses if any are missing, but never downloads them. Use `dnf install ./x.rpm` to install a local file with automatic dependency resolution.

---

## 4. Dependencies

| Kind | Needed when | Example | RPM tag |
| --- | --- | --- | --- |
| build tools | building | gcc, make, pkg-config | BuildRequires |
| compile-time | building | headers `openssl/crypto.h` (`openssl-devel`) | BuildRequires |
| link-time | building | `libcrypto.so` | BuildRequires |
| runtime | running | `libcrypto.so.3` (`openssl-libs`) | Requires |
| weak | optional | extra features | Recommends / Suggests |

Packages depend on **capabilities** (a library soname, a file path, a virtual name), and dnf finds which package provides them.

---

## 5. DNF

### 5.1 Everyday commands

| Command | Purpose |
| --- | --- |
| `dnf search all 'web server'` | search names and descriptions |
| `dnf list 'http*'` / `dnf list installed` | packages by name pattern |
| `dnf info httpd` | details (installed or available) |
| `dnf provides '*/semanage'` (`whatprovides`) | which package contains a file or command |
| `sudo dnf install httpd` | install + dependencies (`-y` to skip the question) |
| `sudo dnf install ./local.rpm` | local file with dependency resolution |
| `sudo dnf remove httpd` | remove it **and packages that depend on it** |
| `sudo dnf upgrade` (`update`) | upgrade everything; `dnf upgrade pkg` for one |
| `dnf check-update` | list available updates |
| `sudo dnf reinstall pkg` | restore original files (edited `%config(noreplace)` files are kept) |
| `sudo dnf autoremove` | remove dependencies nothing needs any more |
| `dnf list --showduplicates httpd` | all available versions |
| `sudo dnf install httpd-2.4.57-5.el9` | a specific version |
| `sudo dnf downgrade pkg` | previous version |
| `sudo dnf makecache --refresh` | refresh metadata only (like `apt update`) |
| `sudo dnf clean all` | delete cached metadata/packages |
| `dnf repoquery --requires pkg` | dependencies of a repository package |

Logs: `/var/log/dnf.log`, `/var/log/dnf.rpm.log`. Configuration: `/etc/dnf/dnf.conf` (`keepcache=False` by default: downloaded RPMs are deleted after install, so offline you can't reinstall a removed package unless you downloaded it).

A new kernel needs a reboot to be used: `uname -r` shows the running one, `rpm -q kernel` the installed ones.

### 5.2 Groups

```bash
dnf group list
dnf group info "Development Tools"
sudo dnf group install "Development Tools"
```

### 5.3 History and undo

```bash
dnf history                    # ID, command line, date, action, number of packages
dnf history info 7             # what transaction 7 changed
sudo dnf history undo 7        # reverse transaction 7 (install ↔ remove)
sudo dnf history rollback 5    # undo everything after transaction 5
```

`undo` reverses **package operations**, not file contents. It's not a snapshot, and it needs the old package versions to still be available in a repository. If you install two packages in one command, they form one transaction and are undone together.

---

## 6. Repositories

A repository is a collection of RPMs plus **metadata** (`repodata/`: package lists, dependencies, checksums). Rocky/RHEL 9 main repos: **BaseOS** (core OS) and **AppStream** (applications, languages, databases, modules). **CRB** (CodeReady Builder) has build dependencies; **EPEL** (Extra Packages for Enterprise Linux) adds community packages and needs CRB.

### Repo files

```ini
# /etc/yum.repos.d/custom.repo
[custom]
name=Custom repository
baseurl=http://content.example.com/rhel9/x86_64/BaseOS
enabled=1
gpgcheck=1
gpgkey=http://content.example.com/rhel9/RPM-GPG-KEY
metadata_expire=1d
skip_if_unavailable=False
```

`[id]` is the short name used on the command line; `baseurl` or `mirrorlist`/`metalink` tells dnf where to download; `gpgcheck=1` + `gpgkey` enforce signatures.

```bash
dnf repolist                    # enabled repos
dnf repolist --all              # incl. disabled
sudo dnf config-manager --add-repo http://example.com/x.repo     # or a baseurl URL
sudo dnf config-manager --set-enabled crb
sudo dnf install epel-release
sudo dnf --enablerepo=epel install htop     # use a disabled repo for this one command
sudo dnf --disablerepo='*' --enablerepo=custom list available
```

`--enablerepo` for one transaction is useful to pull a single tool from a third-party repo without receiving all its updates later.

---

## 7. Modules (AppStream)

A **module** offers several **streams** (parallel versions maintained independently, e.g. nodejs 18/20/22), and **profiles** (package sets for a use case: `common`, `minimal`, `development`).

```bash
dnf module list nodejs
dnf module info --profile nodejs:22
sudo dnf module enable nodejs:22              # select the stream only
sudo dnf module install nodejs:22/common      # enable + install a profile
sudo dnf module switch-to nodejs:24/common    # change stream
sudo dnf module reset nodejs                  # back to default
```

`[d]` = default stream/profile, `[e]` = enabled, `[i]` = installed.

---

## 8. Version locks

```bash
sudo dnf install python3-dnf-plugin-versionlock
sudo dnf versionlock add httpd                # keep it at the installed version
dnf versionlock list                          # /etc/dnf/plugins/versionlock.list
sudo dnf versionlock delete httpd
```

Useful when a legacy application breaks with newer versions. The cost: no security fixes for that package, and it may block upgrades of packages that need a newer version.

---

## 9. Building an RPM (homework), step by step

Goal: package a Bash script plus a config file and a systemd unit as a `noarch` RPM.

**1. Prepare the build tree as a normal user** (never as root: a buggy spec file could overwrite or delete system files, and nothing should be installed by accident):

```bash
sudo dnf install rpm-build rpmdevtools
rpmdev-setuptree          # creates ~/rpmbuild/{BUILD,RPMS,SOURCES,SPECS,SRPMS}
```

**2. Put the sources in a tarball** named `NAME-VERSION.tar.gz` in `~/rpmbuild/SOURCES/`:

```bash
mkdir -p hello-1.0
cp hello.sh hello.conf hello.service hello-1.0/
tar czf ~/rpmbuild/SOURCES/hello-1.0.tar.gz hello-1.0
```

**3. Write the spec file** `~/rpmbuild/SPECS/hello.spec` (`rpmdev-newspec hello` creates a template):

```spec
Name:           hello
Version:        1.0
Release:        1%{?dist}
Summary:        Example greeting service
License:        MIT
BuildArch:      noarch
Source0:        %{name}-%{version}.tar.gz
Requires:       bash
BuildRequires:  systemd-rpm-macros

%description
A small example service packaged for the course.

%prep
%autosetup

%install
install -D -m 0755 hello.sh      %{buildroot}%{_bindir}/hello.sh
install -D -m 0644 hello.conf    %{buildroot}%{_sysconfdir}/hello.conf
install -D -m 0644 hello.service %{buildroot}%{_unitdir}/hello.service

%post
%systemd_post hello.service

%preun
%systemd_preun hello.service

%postun
%systemd_postun_with_restart hello.service

%files
%attr(0755,root,root) %{_bindir}/hello.sh
%config(noreplace) %{_sysconfdir}/hello.conf
%{_unitdir}/hello.service

%changelog
* Sun Dec 13 2026 Andreas <andreas@example.com> - 1.0-1
- First package
```

| Part | Purpose |
| --- | --- |
| header tags | name, version, release, arch, dependencies |
| `%prep` | unpack the sources (`%autosetup`) |
| `%build` | compile (not needed for scripts) |
| `%install` | copy files into `%{buildroot}`, a fake root that becomes the package payload |
| `%files` | exactly which files belong to the package, with attributes |
| `%config(noreplace)` | on upgrade, keep the admin's edited config (new version saved as `.rpmnew`) |
| `%systemd_post` etc. | macros that run `systemctl preset` / daemon-reload correctly |

**4. Build and inspect:**

```bash
rpmbuild -ba ~/rpmbuild/SPECS/hello.spec       # binary + source RPM
ls ~/rpmbuild/RPMS/noarch/                      # hello-1.0-1.el9.noarch.rpm
rpm -qpil ~/rpmbuild/RPMS/noarch/hello-*.rpm
rpm -qp --scripts ~/rpmbuild/RPMS/noarch/hello-*.rpm
```

**5. Install and test:** `sudo dnf install ~/rpmbuild/RPMS/noarch/hello-*.rpm`, `systemctl status hello`.

Installing a unit file does **not** start or enable the service: RHEL's preset policy decides (usually disabled). Auto-starting network services the admin hasn't configured would be a security risk, so the admin runs `systemctl enable --now hello`.

---

## 10. Typical tasks

| Task | Commands |
| --- | --- |
| "Which package provides `semanage`?" | `dnf provides '*/semanage'` |
| "Install the package that contains file X" | `dnf provides X` → `dnf install pkg` |
| "Restore a damaged binary" | `rpm -V pkg` → `dnf reinstall pkg` |
| "Undo yesterday's install" | `dnf history` → `dnf history undo ID` |
| "Add a repository" | `.repo` file in `/etc/yum.repos.d/` or `dnf config-manager --add-repo` |
| "Use nodejs 22" | `dnf module install nodejs:22/common` |
| "Keep httpd at this version" | `dnf versionlock add httpd` |

---

## 11. Common mistakes

| Mistake | Fix |
| --- | --- |
| `rpm -i` and missing dependencies | `dnf install ./file.rpm` |
| `rpm -qD` | `rpm -qR` (or `-qpR` for a file) |
| `rpm -ql` on an `.rpm` file | add `-p`: `rpm -qlp file.rpm` |
| two packages in one `dnf install`, then undo just one | separate transactions |
| building RPMs as root | build as a normal user |
| expecting a packaged service to auto-start | `systemctl enable --now` |
| command not found on a minimal install | `dnf provides '*/cmd'` |
