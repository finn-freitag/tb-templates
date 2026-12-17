#!/bin/sh
# Last build step (packer shutdown_command): generalize and power off.
set -x
# No root logins on devices; the Tossbox user gets doas.
sed -i 's/^#*PermitRootLogin.*/PermitRootLogin no/' /etc/ssh/sshd_config
# Lock root; a failure must fail the build (the build password would stay valid).
usermod -p '*' root || { echo "locking root failed" >&2; exit 1; }
[ "$(awk -F: '$1 == "root" { print $2 }' /etc/master.passwd)" = '*' ] || { echo "root is not locked" >&2; exit 1; }
# Per-device SSH host keys: rc runs ssh-keygen -A on boot when they're missing.
rm -f /etc/ssh/ssh_host_*
rm -f /var/db/tossbox-instance-id /var/log/tossbox-*.log
# Per-device entropy and state: the random seeds must not be shared by clones.
rm -f /etc/random.seed /var/db/host.random
rm -f /var/db/dhcpleased/* /var/db/dhclient.leases.* /var/db/dhcpleased.leases
rm -f /root/.history /root/.ksh_history /root/.viminfo /home/*/.history
rm -f /var/log/messages* /var/log/authlog* /var/log/secure* /var/log/daemon* /var/log/lastlog /var/log/wtmp* /var/log/xferlog* /var/log/maillog*
rm -rf /tmp/* /var/tmp/* /root/.ssh
sync
shutdown -p now
