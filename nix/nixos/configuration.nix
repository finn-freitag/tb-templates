# NixOS configuration of the Tossbox image. Provisioning follows the Tossbox
# Linux conventions: cloud-init reads the agent's NoCloud seed (cidata ISO)
# and creates the default user (tossbox) with password, sudo and SSH keys,
# sets the host name and runs the template's script.
{
  config,
  lib,
  pkgs,
  modulesPath,
  ...
}:
{
  imports = [ (modulesPath + "/profiles/qemu-guest.nix") ];

  system.stateVersion = "26.11";

  services.cloud-init = {
    enable = true;
    network.enable = true;
    # Tools for runcmd and cloudinit.script (run with bash).
    extraPackages = with pkgs; [
      bashInteractive
      coreutils
      gnugrep
      gnused
      systemd
    ];
  };
  # NixOS has no package manager cloud-init could use: everything the
  # agent's seed asks for (qemu-guest-agent, rsync) is in the image.
  services.qemuGuest.enable = true;

  # The host name comes from cloud-init.
  networking.hostName = lib.mkForce "";
  networking.useNetworkd = true;
  networking.useDHCP = lib.mkDefault true;
  # Like the other cloud images: no host firewall, the gateway decides
  # what is exposed.
  networking.firewall.enable = false;

  services.openssh = {
    enable = true;
    settings = {
      # sshd_config is read-only on NixOS, so cloud-init's ssh_pwauth
      # can't change it: allow passwords here.
      PasswordAuthentication = true;
      PermitRootLogin = "prohibit-password";
    };
  };

  # cloud-init writes the user's sudo rule to /etc/sudoers.d.
  security.sudo.extraConfig = ''
    @includedir /etc/sudoers.d
  '';
  users.mutableUsers = true;

  # cloud-init creates the user with shell /bin/bash, which NixOS doesn't have.
  systemd.tmpfiles.rules = [
    "d /etc/sudoers.d 0750 root root -"
    "L+ /bin/bash - - - - ${pkgs.bashInteractive}/bin/bash"
  ];
  environment.shells = [ "/bin/bash" ];

  environment.systemPackages = with pkgs; [
    curl
    git
    htop
    rsync
    vim
  ];
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  # Console on the VNC screen and the serial port.
  boot.kernelParams = [
    "console=tty0"
    (if pkgs.stdenv.hostPlatform.isAarch64 then "console=ttyAMA0,115200" else "console=ttyS0,115200")
  ];
  documentation.nixos.enable = false;
}
