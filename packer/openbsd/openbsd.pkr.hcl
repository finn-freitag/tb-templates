// Builds an OpenBSD qcow2 for the Tossbox libvirt / docker-qemu drivers
// (guest profile "openbsd", see ../../docs/FORMAT.md).
//
// The installer runs unattended (autoinstall with files/install.conf.pkrtpl
// served over Packer's HTTP server); files/provision.sh installs the
// first-boot script that applies the agent's "tbseed" ISO on every device.
//
// Usage: see README.md (./build.sh [x86_64|arm64])

packer {
  required_plugins {
    qemu = {
      source  = "github.com/hashicorp/qemu"
      version = ">= 1.1.8"
    }
  }
}

variable "version" {
  type        = string
  default     = "8.0"
  description = "OpenBSD release."
}

variable "arch" {
  type        = string
  default     = "x86_64"
  description = "Tossbox architecture: x86_64 or arm64 (needs an arm64 build host with KVM)."
  validation {
    condition     = contains(["x86_64", "arm64"], var.arch)
    error_message = "The arch must be x86_64 or arm64."
  }
}

variable "iso_checksum" {
  type        = string
  default     = ""
  description = "Checksum of install<ver>.iso, e.g. sha256:...; default: the release's SHA256 file on the mirror."
}

variable "mirror" {
  type    = string
  default = "https://cdn.openbsd.org/pub/OpenBSD"
}

variable "disk_size" {
  type        = string
  default     = "16G"
  description = "Disk size of the image. OpenBSD can't grow a mounted root file system, so devices use this much of their disk for /."
}

variable "efi_firmware_code" {
  type        = string
  default     = "/usr/share/AAVMF/AAVMF_CODE.fd"
  description = "arm64 only: UEFI firmware."
}

variable "efi_firmware_vars" {
  type    = string
  default = "/usr/share/AAVMF/AAVMF_VARS.fd"
}

variable "build_password" {
  type        = string
  sensitive   = true
  description = "Root password during the build, random per build (build.sh generates it, or set PKR_VAR_build_password); root is locked at the end."
  validation {
    condition     = length(var.build_password) >= 12
    error_message = "The build_password must be at least 12 characters."
  }
}

variable "cpu_model" {
  type        = string
  default     = "qemu64"
  description = "QEMU CPU model for the build. OpenBSD's kernel hangs at cpu0 with \"host\" on some nested-KVM hosts; the image itself is CPU independent."
}

variable "headless" {
  type    = bool
  default = true
}

variable "output_dir" {
  type    = string
  default = "output"
}

locals {
  obsd_arch = var.arch == "x86_64" ? "amd64" : "arm64"
  nodot     = replace(var.version, ".", "")
  name      = "tossbox-openbsd-${var.version}-${var.arch}"
  arm       = var.arch == "arm64"
  checksum  = var.iso_checksum != "" ? var.iso_checksum : "file:${var.mirror}/${var.version}/${local.obsd_arch}/SHA256"
  // QEMU user networking: the host is 10.0.2.2. The port is fixed because
  // install.conf (served by Packer) must contain the disklabel URL.
  http_port = 8687
}

source "qemu" "openbsd" {
  iso_url      = "${var.mirror}/${var.version}/${local.obsd_arch}/install${local.nodot}.iso"
  iso_checksum = local.checksum

  vm_name          = "${local.name}.qcow2"
  output_directory = "${var.output_dir}/${local.name}"
  format           = "qcow2"
  disk_size        = var.disk_size
  disk_interface   = "virtio"
  disk_compression = true
  disk_discard     = "unmap"
  net_device       = "virtio-net"
  accelerator      = "kvm"
  cpu_model        = local.arm ? "host" : var.cpu_model
  memory           = 1024
  cpus             = 2
  headless         = var.headless

  qemu_binary       = local.arm ? "qemu-system-aarch64" : "qemu-system-x86_64"
  machine_type      = local.arm ? "virt" : "q35"
  cdrom_interface   = local.arm ? "virtio-scsi" : "ide"
  efi_boot          = local.arm
  efi_firmware_code = local.arm ? var.efi_firmware_code : null
  efi_firmware_vars = local.arm ? var.efi_firmware_vars : null

  http_port_min = local.http_port
  http_port_max = local.http_port
  http_content = {
    "/install.conf" = templatefile("${path.root}/files/install.conf.pkrtpl", {
      root_password = var.build_password
      http          = "10.0.2.2:${local.http_port}"
      version       = var.version
      arch          = local.obsd_arch
    })
    "/disklabel" = file("${path.root}/files/disklabel")
  }

  // bsd.rd boots after a few seconds; choose (A)utoinstall and give the
  // response file URL (DHCP doesn't point to one).
  boot_wait = "40s"
  boot_command = [
    "A<enter><wait5>",
    "http://{{ .HTTPIP }}:{{ .HTTPPort }}/install.conf<enter>",
  ]

  communicator = "ssh"
  ssh_username = "root"
  ssh_password = var.build_password
  ssh_timeout  = "45m"

  shutdown_command = "/bin/sh /tmp/cleanup.sh"
  shutdown_timeout = "10m"
}

build {
  sources = ["source.qemu.openbsd"]

  provisioner "file" {
    source      = "${path.root}/files/tossbox-firstboot"
    destination = "/tmp/tossbox-firstboot"
  }

  provisioner "file" {
    source      = "${path.root}/files/cleanup.sh"
    destination = "/tmp/cleanup.sh"
  }

  provisioner "shell" {
    script = "${path.root}/files/provision.sh"
  }
}
