# OpenBSD image

OpenBSD publishes no cloud images and has no cloud-init, so `templates/openbsd-8-0.yaml` uses an image built here with Packer:

- unattended install from the official `install80.iso` (autoinstall, `files/install.conf.pkrtpl`): GPT, one `/` partition (16 GB disk, no swap), no X sets, serial console on `com0`, DHCP on `vio0`
- `syspatch` (release security fixes), `rsync`
- `/usr/local/libexec/tossbox-firstboot` (`files/tossbox-firstboot`), run from `/etc/rc.local`: applies the agent's seed ISO once per device (guest profile `openbsd`, format in [docs/FORMAT.md](../../docs/FORMAT.md#openbsd-profile)): host name, user in `wheel` with password and SSH keys, packages, setup script
- cleanup before shutdown: root locked (the build fails if that doesn't work), `/etc/random.seed`, `/var/db/host.random`, shell history, DHCP leases and logs removed, so clones don't share entropy or state
- `doas` for `wheel` without a password, no root login (root's password is locked), no SSH host keys (generated on each device's first boot)

## Build

Requirements: Linux with KVM, `packer`, `qemu` (`qemu-system-x86_64`; for arm64 `qemu-system-aarch64` on an arm64 host plus AAVMF firmware), internet access (ISO and packages).

```bash
./build.sh             # x86_64, OpenBSD 8.0
./build.sh arm64       # on an arm64 host
./build.sh x86_64 8.1  # another release
```

About 10 minutes (tested: x86_64 build on a nested-KVM host, then a device booted with a `tbseed` ISO: host name, user, password, SSH key, doas and setup script applied). Result: `output/tossbox-openbsd-<version>-<arch>/tossbox-openbsd-<version>-<arch>.qcow2`. Copy it to `<data_dir>/images/` on every node that should offer OpenBSD (file name as in the template). Devices are linked clones, so build a new file (and bump the template `version`) instead of changing it.

The build VM uses the CPU model `qemu64` (`-var cpu_model=...`): OpenBSD's kernel hangs while attaching `cpu0` with `host` on some nested-KVM hosts. The image itself doesn't depend on it.

The Packer HTTP server uses the fixed port 8687 (the response file contains the disklabel template URL). Watch the install with `PACKER_EXTRA_ARGS="-var headless=false"` or over the VNC address Packer prints.

## Integrity of the install media

The installer reads the sets from the install ISO (`cd0`). That ISO contains `SHA256` but **no `SHA256.sig`**, so `signify` verification of the sets isn't possible there and the installer's prompt "Directory does not contain SHA256.sig. Continue without verification" is answered with yes (`install.conf.pkrtpl`). Any other verification failure still stops the install. Instead the ISO as a whole is verified by Packer against the release's `SHA256` file on the mirror over HTTPS (`iso_checksum`). For a stronger guarantee verify the mirror's `SHA256.sig` with the release's signify key (`signify -C -p /etc/signify/openbsd-80-base.pub -x SHA256.sig install80.iso`) and pass the result as `-var iso_checksum=sha256:...` via `PACKER_EXTRA_ARGS`. `syspatch` and `pkg_add` in `provision.sh` verify their downloads with signify themselves.

The build password is random per build (`build.sh`); the Packer HTTP server that serves `install.conf` listens only during the install.

## Agent support

The `openbsd` guest profile needs tb-agent support (seed ISO with volume label `tbseed`, see docs/FORMAT.md) and the `bsd` family enabled for the libvirt / docker-qemu drivers. Until then, the agent rejects devices of this template (unsupported guest profile).
