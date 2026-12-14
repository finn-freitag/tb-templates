# NixOS image

`templates/nixos-26-11.yaml` boots a NixOS qcow2 built from this flake. It follows the Tossbox Linux conventions, so the agent provisions it with the usual NoCloud `cidata` seed:

- **cloud-init** (`services.cloud-init`, networkd): host name, user `tossbox` with password, sudo and SSH keys, `cloudinit.script`.
- Preinstalled instead of installed on first boot (NixOS has no package manager cloud-init could use, the `packages` list of the seed is ignored): QEMU guest agent, rsync, git, curl, vim, htop.
- `sshd` allows password logins (its config is read-only on NixOS, cloud-init can't change it), no firewall (the Tossbox gateway decides what is exposed), `/bin/bash` exists for the user cloud-init creates.
- Flakes and the `nix` command are enabled; `sudo nixos-rebuild` works with your own configuration in `/etc/nixos`.
- The root partition grows to the device's disk on first boot.

Official alternatives checked: nixos.org/Hydra publish ISOs and an Amazon image, but the Amazon image reads EC2 metadata (amazon-init), not a NoCloud seed, so it can't be provisioned by the agent. Hence the own build.

## Build

```bash
nix build .#x86_64   # on x86_64-linux: BIOS qcow2 (nixpkgs image variant "qemu")
nix build .#arm64    # on aarch64-linux: UEFI qcow2 ("qemu-efi")
```

The build needs KVM (`/dev/kvm`) and about 5 GB in `/nix/store`. The result is `result/nixos-image-*.qcow2`. `flake.lock` pins nixpkgs; `nix flake update` moves to the newest `nixos-26.11` commit.

## Publish

`.github/workflows/nixos-image.yml` builds both architectures (GitHub's `ubuntu-latest` and `ubuntu-24.04-arm` runners) on every change below `nix/nixos/` on `main` or when started manually, compresses the images and publishes them as a release `nixos-26.11-<date>-<run>` with the files

- `tossbox-nixos-26.11-x86_64.qcow2`
- `tossbox-nixos-26.11-arm64.qcow2`
- `SHA256SUMS`

Each build gets its own release, because agents cache images by URL. After a release, update the template:

```yaml
  libvirt:
    url: https://github.com/finn-freitag/tb-templates/releases/download/<tag>/tossbox-nixos-26.11-x86_64.qcow2
    format: qcow2
    sha256: <from SHA256SUMS>
```

(the same for `docker_qemu.boot_image` / `docker_qemu.boot_image_sha256` and the arm64 variant), bump `version` and regenerate `catalog.json`.

## Without a release

Until a release exists the template uses `local:` images: copy the built image to every node that should offer NixOS, with the file name from the template:

```bash
scp result/nixos-image-*.qcow2 node:/var/lib/tb-agent/images/tossbox-nixos-26.11-x86_64.qcow2
```

The dashboard only offers nodes that have the file.
