{
  modulesPath,
  pkgs,
  lib,
  config,
  ...
}:
{
  imports = [
    "${modulesPath}/profiles/minimal.nix"
    "${modulesPath}/profiles/perlless.nix"
    "${modulesPath}/profiles/headless.nix"
  ];

  programs = {
    nano.enable = false;
  };
  security.pam.services.login.updateWtmp = lib.mkForce false;

  nixpkgs.overlays = [
    # Final is the recursive/closure pkgs, prev is the non-recursive pkgs
    (final: prev: {
      util-linux = prev.util-linux.override {
        fetchurl = prev.stdenv.fetchurlBoot;
        cryptsetupSupport = false;
        nlsSupport = false;
        ncursesSupport = false;
        pamSupport = false;
        shadowSupport = false;
        systemdSupport = false;
        translateManpages = false;
        withLastlog = false;
      };
    })
  ];

  systemd.package = pkgs.systemdMinimal;

  environment.corePackages = lib.mkForce [ ];

  nix.enable = false;
  system.tools = {
    nixos-build-vms.enable = false;
    nixos-enter.enable = false;
    nixos-generate-config.enable = false;
    nixos-install.enable = false;
    nixos-option.enable = false;
    nixos-rebuild.enable = false;
    nixos-version.enable = false;
  };

  boot = {
    initrd.systemd.tpm2.enable = false;
    postBootCommands =
      # Overwrite the ones from <nixos/modules/installer/sd-card/sd-image.nix>
      lib.mkForce (
        let
          expandOnBoot = lib.optionalString config.sdImage.expandOnBoot ''
            # Figure out device names for the boot device and root filesystem.
            rootPart=$(${pkgs.util-linux}/bin/findmnt -n -o SOURCE /)
            bootDevice=$(lsblk -npo PKNAME $rootPart)
            partNum=$(lsblk -npo MAJ:MIN $rootPart | ${pkgs.gawk}/bin/awk -F: '{print $2}')

            # Resize the root partition and the filesystem to fit the disk
            echo ",+," | sfdisk -N$partNum --no-reread $bootDevice
            ${pkgs.parted}/bin/partprobe
            ${pkgs.e2fsprogs}/bin/resize2fs $rootPart
          '';
          inherit (config.sdImage) nixPathRegistrationFile;
        in
        ''
          # On the first boot do some maintenance tasks
          if [ -f ${nixPathRegistrationFile} ]; then
            set -euo pipefail
            set -x

            ${expandOnBoot}

            # Prevents this from running on later boots.
            rm -f ${nixPathRegistrationFile}
          fi
        ''
      );
  };
}
