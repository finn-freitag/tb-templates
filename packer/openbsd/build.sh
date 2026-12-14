#!/usr/bin/env bash
# Build the Tossbox OpenBSD image.
#
#   ./build.sh [x86_64|arm64] [version]
#
# Needs: packer, qemu (KVM; arm64 needs an arm64 host and AAVMF firmware).
set -euo pipefail
cd "$(dirname "$0")"

arch=${1:-x86_64}
version=${2:-8.0}
packer init .
packer build -var "arch=$arch" -var "version=$version" ${PACKER_EXTRA_ARGS:-} .

name=tossbox-openbsd-$version-$arch
echo
echo "Done: output/$name/$name.qcow2"
echo "Copy it to each node:  <data_dir>/images/$name.qcow2"
