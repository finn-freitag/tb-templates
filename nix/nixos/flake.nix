# NixOS image for Tossbox: qcow2 with cloud-init (NoCloud), so the agent
# provisions it like the other Linux cloud images.
#
#   nix build .#x86_64      # BIOS qcow2 for x86_64 nodes
#   nix build .#arm64       # UEFI qcow2 for arm64 nodes (build on aarch64-linux)
#
# Built and published as a GitHub release by .github/workflows/nixos-image.yml.
{
  description = "NixOS cloud image for Tossbox";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

  outputs =
    { self, nixpkgs }:
    let
      system =
        hostPlatform:
        nixpkgs.lib.nixosSystem {
          modules = [
            ./configuration.nix
            { nixpkgs.hostPlatform = hostPlatform; }
          ];
        };
    in
    {
      nixosConfigurations = {
        tossbox-x86_64 = system "x86_64-linux";
        tossbox-arm64 = system "aarch64-linux";
      };

      # nixpkgs' image builders (system.build.images): "qemu" is a BIOS
      # qcow2, "qemu-efi" a UEFI one (the only option on arm64).
      packages.x86_64-linux = {
        x86_64 = self.nixosConfigurations.tossbox-x86_64.config.system.build.images.qemu;
        default = self.packages.x86_64-linux.x86_64;
      };
      packages.aarch64-linux = {
        arm64 = self.nixosConfigurations.tossbox-arm64.config.system.build.images.qemu-efi;
        default = self.packages.aarch64-linux.arm64;
      };
    };
}
