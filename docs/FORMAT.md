# Template format

A template ("egg") describes **what** runs on a device: the OS image, how the guest is provisioned, and which drivers and services it supports.

Sources:
- Each template is one YAML file in `templates/<id>.yaml`.
- `catalog.json` at the repo root is generated from all template files (`go run ./cmd/catalog`, checked in CI). The dashboard loads catalogs from `TOSSBOX_TEMPLATE_SOURCES`, which can be URLs to `catalog.json` or local directories with `*.yaml` files. The default is `https://raw.githubusercontent.com/finn-freitag/tb-templates/main/catalog.json`.

## Fields

```yaml
id: debian-13                 # unique, [a-z0-9-]
name: Debian 13 (Trixie)
description: Official Debian generic cloud image
version: "1"                  # bump when the image or provisioning changes
family: linux                 # linux | bsd | windows | android | macos | ios | chromeos | browser
icon: debian                  # optional, UI hint
guest_profile: cloud-init     # cloud-init | cloudbase-init | openbsd | android | tart | phone | none
readiness: ssh                # ssh | rdp | adb | vnc | http | https | none (vnc/http/https: TCP connect)
default_user: tossbox         # user created / used for ssh, rdp, vnc
supported_services: [ssh, vnc, http, https]
service_ports:                # optional overrides of internal ports
  ssh: 22
min_resources:    { vcpus: 1, ram_mb: 512,  storage_gb: 8 }
default_resources: { vcpus: 2, ram_mb: 2048, storage_gb: 20 }
license: false                # true: Windows license options are offered
arch: [x86_64]                # host architectures the images (below) run on
images:                       # one entry per compatible driver
  libvirt:
    url: https://cloud.debian.org/images/cloud/trixie/latest/debian-13-genericcloud-amd64.qcow2
    format: qcow2
    sha256: ""                # optional
  docker-qemu:
    url: docker://qemux/qemu:latest
    format: container
params:                       # free-form, passed to the driver (TemplateSpec.params)
  os_variant: debian13
arch_variants:                # optional: more architectures with their own images
  arm64:
    images:                   # replaces `images` on arm64 nodes
      libvirt:
        url: https://cloud.debian.org/images/cloud/trixie/latest/debian-13-genericcloud-arm64.qcow2
        format: qcow2
      docker-qemu:
        url: docker://qemux/qemu-arm:latest
        format: container
    params:                   # merged over `params` on arm64 nodes
      firmware: efi
      docker_qemu.boot_image: https://cloud.debian.org/images/cloud/trixie/latest/debian-13-genericcloud-arm64.qcow2
```

- The list of compatible drivers is the set of keys in `images` (plus those of all `arch_variants`).
- `params` are passed through as strings.

## Architectures

Nodes report their architecture as `x86_64` or `arm64`. A template runs on:

- every architecture in `arch`, with the top-level `images` and `params`. Use this for images that work on several architectures, e.g. multi-arch container images (`docker://`, `incus:`), so `arch: [arm64, x86_64]` with one image is fine there;
- every key of `arch_variants`, with that variant's own `images`. The variant's `images` **replace** the top-level ones (a driver missing in the variant isn't offered on that architecture), and its `params` are **merged over** the top-level `params` (e.g. a different `docker_qemu.boot_image`).

An architecture must not be in both `arch` and `arch_variants`. The dashboard only places a device on a node whose architecture has an image for the chosen driver, and sends the agent the image and params of the node's architecture. Nodes that don't report an architecture (old agents) get the top-level images.

Backwards compatibility: `arch_variants` is additive. Dashboards that don't know it ignore the field and only see the top-level `arch` / `images`, so they never send an x86_64 image to an arm64 node. Keep the existing x86_64 images at the top level and add other architectures as variants.

ARM64 conventions: VMs boot with UEFI (`firmware: efi`, the only option on arm64), docker-qemu uses `docker://qemux/qemu-arm` (ARM guests) instead of `qemux/qemu`, and Windows on ARM would use `dockurr/windows-arm`.

## Formats and special cases

- `format`: `qcow2`, `raw`, `img`, `iso`, `vhdx` (Hyper-V images), `container` (docker images and lxc/incus-vm image server aliases), `oci` (orchard/tart), `none` (usb-phone).
- `usb-phone` templates use `url: ""` and `format: none`; templates with the `phone` profile may have empty `supported_services` and zero resources.
- `https://` images ending in `.zip`, `.tar.xz`, `.tar.gz`, `.xz` or `.gz` are unpacked by the agent (zip/tar: the largest file is the disk image; `sha256` refers to the archive).
- Validation rules (enforced by `cmd/catalog`): RDP/VNC only for `linux`, `bsd`, `windows`, `macos`, `chromeos` and `browser`; the readiness service must be in `supported_services`; each driver only runs certain families (libvirt: linux, bsd, windows, chromeos; docker-qemu: linux, bsd, windows; lxc: linux; incus-vm: linux; proxmox: linux, windows; hyperv: linux, windows; microvm: linux; android: android; orchard: macos; usb-phone: android, ios; browser: browser). The same rules apply to the images of every `arch_variants` entry.
- `sdk:system-images;android-<api>;<tag>;<abi>` images (format `dir`) are Android SDK packages for the android driver's `emulator` backend (e.g. `google_apis_playstore`); the agent installs them with sdkmanager if its admin accepted the Android SDK license. Param `android.backend: emulator` selects the backend; `emulator.width`, `emulator.height`, `emulator.dpi` set the display.
- Guest profile `none`: the image is used as it is, without a seed (ChromeOS, browsers).

## Known params

Params are passed to the driver as `TemplateSpec.params`. Driver-specific keys are namespaced by driver; unknown keys are ignored.

| Param | Used by | Meaning |
|---|---|---|
| `os_variant` | libvirt | osinfo hint |
| `cloudinit.packages` | libvirt, docker-qemu, lxc, incus-vm (cloud-init profile) | extra packages installed on first boot (space or comma separated) |
| `cloudinit.script` | libvirt, docker-qemu, lxc, incus-vm (cloud-init profile) | shell script run once as root after the packages; output in `/var/log/tossbox-setup.log`. Combine with `readiness: rdp` (or another service the script starts) so the device only turns ready when the script is done |
| `tpm`, `secure_boot` | libvirt (Windows) | `"true"`/`"false"` |
| `hyperv.secure_boot` | hyperv | `off` for Linux images whose boot loader is not signed with the Microsoft UEFI CA (Hyper-V enables Secure Boot with that template by default); `on` overrides the node config |
| `disk_bus`, `video`, `net_model` | libvirt | disk bus (`virtio`, `sata`), video model, NIC model (`virtio`, `e1000e`) overrides |
| `firmware` | libvirt (non-Windows) | `efi`: boot with UEFI (secure boot off); default BIOS |
| `gpu` | dashboard | `required`: devices always get a GPU; `recommended`: GPU by default when a node offers one |
| `browser.env.<NAME>` | browser | container environment; `{password}`, `{user}` and `{hostname}` are replaced |
| `browser.shm_mb` | browser | `/dev/shm` size in MiB (Chromium needs ≥ 1024) |
| `docker_qemu.boot_image` | docker-qemu (Linux, BSD) | cloud image URL (qcow2/img/raw; archives such as `.qcow2.xz` or `.tar.xz` are unpacked and the disk format is detected), fetched by the agent, booted by qemux/qemu as `/boot.<ext>` together with the cidata seed |
| `docker_qemu.boot_image_sha256` | docker-qemu | optional checksum of the boot image |
| `docker_qemu.boot` | docker-qemu | qemux built-in OS name (no provisioning), only used without `boot_image` |
| `docker_qemu.version` | docker-qemu (Windows) | dockur `VERSION` (`11`, `2025`, …) |
| `docker_qemu.edition`, `docker_qemu.language` | docker-qemu (Windows) | dockur `EDITION`, `LANGUAGE` |
| `docker_qemu.prepared_storage` | docker-qemu (Windows) | `local:<dir>` with an installed dockur `/storage` snapshot (skips the install; keeps the snapshot's password) |
| `microvm.backend` | microvm | `firecracker` or `cloud-hypervisor`; default: the node's `drivers.microvm.backend`, else the first installed VMM (a device param `microvm.backend` overrides it) |
| `microvm.kernel`, `microvm.kernel_sha256` | microvm | uncompressed kernel (`vmlinux`) for direct boot: `https://`, `local:<file>` or an absolute path on the node. Required for Firecracker; Cloud Hypervisor uses it with `microvm.boot: kernel` |
| `microvm.firmware`, `microvm.firmware_sha256` | microvm (cloud-hypervisor) | UEFI firmware (`CLOUDHV.fd`) that boots the image's own kernel (default boot mode of Cloud Hypervisor) |
| `microvm.boot` | microvm | `kernel` or `firmware`; default `kernel` for Firecracker, `firmware` for Cloud Hypervisor when a firmware is known |
| `microvm.root` | microvm | root device of the image for kernel boot (default `/dev/vda1`: first partition of a GPT disk; `/dev/vda`: filesystem on the whole disk) |
| `microvm.cmdline` | microvm | extra kernel arguments |
| `microvm.seed` | microvm | how cloud-init is seeded: `inject` (files written into the ext4 root filesystem, default for kernel boot) or `iso` (seed disk, default for firmware boot) |
| `lxc.type` | lxc | `container` (default) or `virtual-machine` |
| `incus_vm.secureboot` | incus-vm | `false` turns Secure Boot off for the VM (images whose kernel isn't signed, e.g. Arch) |
| `incus_vm.packages` | incus-vm | like `lxc.packages` |
| `lxc.packages` | lxc | packages cloud-init installs (space or comma separated); default `openssh-server`, since `images:` cloud variants ship without an SSH server |
| `android.backend` | android | `redroid`, `cuttlefish` or `emulator` (a device param `backend` overrides it) |
| `emulator.width`, `emulator.height`, `emulator.dpi` | android (emulator) | display size and density (defaults 1080x1920, 420) |
| `redroid.width`, `redroid.height`, `redroid.dpi` | android (redroid) | display size / density |
| `redroid.requires_ashmem` | android (redroid) | `"true"`: the image needs the ashmem kernel driver; creation fails with a clear message on nodes without it |
| `orchard.image_username`, `orchard.image_password` | orchard | credentials baked into the Tart image; Orchard connects with them and the agent sets the generated password after boot |

Cuttlefish templates use `images.android.url: local:<dir>` (format `dir`): a directory below the node's `drivers.android.cuttlefish.images_dir` with images fetched via `cvd fetch` (see tb-agent `docs/drivers/android.md`).

## Image URL schemes

| Scheme | Meaning |
|---|---|
| `https://…` | downloaded and cached by the agent (checksum verified if `sha256` set) |
| `local:<file>` | file that must exist in the agent's image directory, e.g. a licensed Windows golden image built with Packer from `packer/` (`.vhdx` for hyperv) |
| `docker://<ref>` | container image (docker-qemu, android/redroid, browser) |
| `local:<dir>` (format `dir`) | android/cuttlefish: image directory below `images_dir` |
| `oci://<ref>` | OCI VM image (orchard/tart) |
| `https://….qcow2` | incus-vm: plain cloud image, imported once into Incus (see tb-agent `docs/drivers/incus-vm.md`) |
| `incus:<remote>:<alias>` | Incus/LXC image, e.g. `incus:images:debian/13/cloud` (lxc and incus-vm drivers; incus-vm picks the VM variant of the image) |

## Guest profiles

| Profile | Used for | How the agent provisions |
|---|---|---|
| `cloud-init` | Linux VMs and containers, FreeBSD | NoCloud seed (ISO labeled `cidata`, or Incus `cloud-init.*` config): hostname, `default_user` with password, SSH keys, enable password SSH login. FreeBSD (family `bsd`) reads it with **nuageinit** from the base system, which supports a subset of cloud-config (see below) |
| `openbsd` | OpenBSD | ISO labeled `tbseed` with plain files, read on boot by `tossbox-firstboot` baked into the image (`packer/openbsd`), see below |
| `cloudbase-init` | Windows | Same NoCloud `cidata` ISO, read by **cloudbase-init** that is preinstalled in the golden image. User data is a PowerShell script (`#ps1_sysnative`): set the password, product key + activation, enable RDP with NLA and OpenSSH |
| `android` | redroid / Cuttlefish | adb settings after boot |
| `tart` | macOS via Orchard | Orchard VM spec + SSH (password change via SSH after boot) |
| `phone` | physical phones | reset + setup flow of the usb-phone driver |

### cloud-init on FreeBSD (family `bsd`)

The official `BASIC-CLOUDINIT` images run **nuageinit** (FreeBSD 14.1+), which understands `hostname`, `users` (`name`, `passwd`/`plain_text_passwd`, `ssh_authorized_keys`, `shell`, `groups`, `sudo`, `doas`), `chpasswd`, `ssh_pwauth`, `ssh_authorized_keys`, `packages` (installed with `pkg`), `write_files` and `runcmd`. There is no systemd, bash or sudo in the base system, so the agent builds the seed for `family: bsd` slightly differently from Linux: shell `/bin/sh`, `sudo` (and `rsync`) as packages, sshd restarted with `service sshd restart`, `cloudinit.script` run with `/bin/sh`. Images that are `.qcow2.xz` are unpacked by the agent.

### `openbsd` profile

OpenBSD has no cloud-init. The image built with `packer/openbsd` contains `/usr/local/libexec/tossbox-firstboot`, run from `/etc/rc.local` on every boot. It mounts the first CD (`cd0`/`cd1`, ISO 9660) that contains a file `instance_id` and, when the instance id differs from the last one applied (`/var/db/tossbox-instance-id`), applies it. The agent writes an ISO 9660 image with volume label `tbseed` and these plain-text files (names lowercase, no extension except `setup.sh`):

| File | Content |
|---|---|
| `instance_id` | device id (one line) |
| `hostname` | host name (one line) |
| `user` | `default_user` (one line) |
| `password` | the device password (one line, plain text like the cloud-init seed; hashed in the guest with `encrypt`) |
| `ssh_keys` | SSH public keys, one per line (optional) |
| `packages` | packages for `pkg_add`, whitespace separated (optional, from `cloudinit.packages`) |
| `setup.sh` | script run once as root with `/bin/sh`, output in `/var/log/tossbox-setup.log` (optional, from `cloudinit.script`) |

The guest creates the user (group `wheel`, shell `/bin/ksh`), sets the password and SSH keys, allows `doas` for `wheel` without a password, sets the host name, installs the packages, runs the script and enables password SSH logins. SSH host keys are generated per device on first boot (the image ships without them). Nothing in the files is evaluated as shell code except `setup.sh`.

## Default internal service ports

`ssh` 22, `rdp` 3389, `vnc` 5900, `adb` 5555, `http` 80, `https` 443.

## catalog.json

```json
{
  "schema": 1,
  "generated_at": "2026-11-22T16:00:00Z",
  "templates": [ { "...same fields as YAML, as JSON..." } ]
}
```
