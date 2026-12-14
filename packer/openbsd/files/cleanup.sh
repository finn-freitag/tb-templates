#!/bin/sh
# Last build step (packer shutdown_command): generalize and power off.
set -x
# No root logins on devices; the Tossbox user gets doas.
sed -i 's/^#*PermitRootLogin.*/PermitRootLogin no/' /etc/ssh/sshd_config
usermod -p '*' root
# Per-device SSH host keys: rc runs ssh-keygen -A on boot when they're missing.
rm -f /etc/ssh/ssh_host_*
rm -f /var/db/tossbox-instance-id /var/log/tossbox-*.log
rm -rf /tmp/* /root/.ssh
shutdown -p now
