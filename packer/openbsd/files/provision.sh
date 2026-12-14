#!/bin/sh
# Build-time setup of the Tossbox OpenBSD image (runs as root over SSH).
set -eux

echo https://cdn.openbsd.org/pub/OpenBSD >/etc/installurl
# Security fixes of the release (kernel ones apply on the devices' boot).
syspatch || true
pkg_add -I rsync--

install -m 755 /tmp/tossbox-firstboot /usr/local/libexec/tossbox-firstboot
touch /etc/rc.local
grep -q tossbox-firstboot /etc/rc.local || echo '/usr/local/libexec/tossbox-firstboot' >>/etc/rc.local

# wheel members (the Tossbox user) may use doas without a password, like sudo on Linux.
echo 'permit nopass keepenv :wheel' >/etc/doas.conf
chmod 600 /etc/doas.conf
