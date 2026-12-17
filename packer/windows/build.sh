#!/usr/bin/env bash
# Build a Windows golden image for the Tossbox libvirt driver.
#
#   ./build.sh <windows-10-pro|windows-11-pro|windows-server-2022|windows-server-2025> <windows.iso> [virtio-win.iso]
#
# Needs: packer, qemu (KVM), swtpm, xorriso, openssl, OVMF/edk2 firmware.
# On NixOS:  NIXPKGS_ALLOW_UNFREE=1 nix-shell ../../shell.nix --arg withPacker true
set -euo pipefail
cd "$(dirname "$0")"

name=${1:?usage: $0 <windows-10-pro|windows-11-pro|windows-server-2022|windows-server-2025> <windows.iso> [virtio-win.iso]}
iso=${2:?missing Windows ISO}
virtio_iso=${3:-}
vars="$name.pkrvars.hcl"
[[ -f $vars ]] || { echo "unknown image $name (no $vars)" >&2; exit 1; }
[[ -f $iso ]] || { echo "ISO not found: $iso" >&2; exit 1; }

# Pinned virtio-win release and its SHA-256 (override both for another release).
VIRTIO_WIN_VERSION=${VIRTIO_WIN_VERSION:-0.1.302-1}
PINNED_SHA256=303f7ae40dad495d6ae474fdc571df58958a4dbc5c37a522d80f9a203867949d

mkdir -p build
if [[ -z $virtio_iso ]]; then
  VIRTIO_WIN_SHA256=${VIRTIO_WIN_SHA256:-$PINNED_SHA256}
  virtio_iso=build/virtio-win.iso
  if [[ ! -f $virtio_iso ]]; then
    echo "Downloading virtio-win $VIRTIO_WIN_VERSION..."
    curl -fL -o "$virtio_iso.part" "https://fedorapeople.org/groups/virt/virtio-win/direct-downloads/archive-virtio/virtio-win-$VIRTIO_WIN_VERSION/virtio-win-${VIRTIO_WIN_VERSION%-*}.iso"
    mv "$virtio_iso.part" "$virtio_iso"
  fi
fi
# Verify the ISO (downloaded or given): virtio-win publishes no checksum, so the
# hash of the pinned release is kept here. A custom ISO needs VIRTIO_WIN_SHA256.
if [[ -n ${VIRTIO_WIN_SHA256:-} ]]; then
  actual=$(sha256sum "$virtio_iso" | awk '{print $1}')
  if [[ $actual != "$VIRTIO_WIN_SHA256" ]]; then
    echo "virtio-win ISO checksum mismatch: $actual (expected $VIRTIO_WIN_SHA256)" >&2
    [[ $virtio_iso == build/virtio-win.iso ]] && rm -f "$virtio_iso"
    exit 1
  fi
fi
if [[ ! -f build/virtio/virtio-win-guest-tools.exe ]]; then
  rm -rf build/virtio && mkdir -p build/virtio
  xorriso -osirrox on -indev "$virtio_iso" -extract / build/virtio >/dev/null
  chmod -R u+w build/virtio
fi

# Locate UEFI firmware (override with OVMF_CODE / OVMF_VARS).
find_fw() {
  for f in "$@"; do [[ -f $f ]] && { echo "$f"; return; }; done
}
qemu_share="$(dirname "$(readlink -f "$(command -v qemu-system-x86_64)")")/../share/qemu"
OVMF_CODE=${OVMF_CODE:-$(find_fw /usr/share/OVMF/OVMF_CODE_4M.fd /usr/share/OVMF/OVMF_CODE.fd /usr/share/edk2/ovmf/OVMF_CODE.fd /usr/share/edk2/x64/OVMF_CODE.4m.fd "$qemu_share/edk2-x86_64-code.fd")}
OVMF_VARS=${OVMF_VARS:-$(find_fw /usr/share/OVMF/OVMF_VARS_4M.fd /usr/share/OVMF/OVMF_VARS.fd /usr/share/edk2/ovmf/OVMF_VARS.fd /usr/share/edk2/x64/OVMF_VARS.4m.fd "$qemu_share/edk2-i386-vars.fd")}
[[ -n $OVMF_CODE && -n $OVMF_VARS ]] || { echo "OVMF firmware not found; set OVMF_CODE and OVMF_VARS" >&2; exit 1; }

# Random password for the temporary "packer" build account (per build, never stored).
export PKR_VAR_build_password=${PKR_VAR_build_password:-"Tb1!$(openssl rand -hex 16)"}

packer init .
packer build \
  -var-file="$vars" \
  -var "iso_url=$(readlink -f "$iso")" \
  -var "virtio_dir=$(readlink -f build/virtio)" \
  -var "efi_firmware_code=$OVMF_CODE" \
  -var "efi_firmware_vars=$OVMF_VARS" \
  ${PACKER_EXTRA_ARGS:-} \
  .

echo
echo "Done: output/$name/$name.qcow2"
echo "Copy it to each libvirt node:  <data_dir>/images/$name.qcow2"
