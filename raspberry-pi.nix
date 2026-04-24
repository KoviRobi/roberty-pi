{
  inputs,
  inputs',
  modulesPath,
  config,
  pkgs,
  lib,
  ...
}:
{
  imports = [
    "${inputs.nixos-hardware}/raspberry-pi/5"
    "${inputs.nixos-hardware}/raspberry-pi/common"
    "${inputs.nixos-hardware}/raspberry-pi/common/config-txt.nix"
    "${modulesPath}/installer/sd-card/sd-image.nix"
  ];

  hardware = {
    # Also include overlays (.dtbo) not just device trees (.dtb)
    deviceTree.filter = "*.dtb*";
    # Set from sd-image.nix but we don't need all the hardware
    enableAllHardware = lib.mkForce false;
    firmware = [
      (pkgs.callPackage "${inputs.nixos-hardware}/raspberry-pi/common/raspberry-pi-wireless-firmware.nix"
        { }
      )
    ];

    raspberry-pi.configtxt.settings = {
      pi5 = {
        kernel = "u-boot-arm64.bin";
        enable_rp1_uart = true;
        # Boot in 64-bit mode.
        arm_64bit = true;
        # U-Boot needs this to work, regardless of whether UART is actually
        # used or not.  Look in arch/arm/mach-bcm283x/Kconfig in the U-Boot
        # tree to see if this is still a requirement in the future.
        enable_uart = true;
        # Prevent the firmware from smashing the framebuffer setup done
        # by the mainline kernel when attempting to show low-voltage or
        # overtemperature warnings.
        avoid_warnings = true;
      };
      cm5 = {
        dtoverlay = [ "bcm2712d0" ];
      };
    };
  };

  boot = {
    loader = {
      grub.enable = false;
      generic-extlinux-compatible.enable = true;
    };

    consoleLogLevel = lib.mkDefault 7;

    kernelParams = [
      "console=ttyAMA10,115200n8" # Debug header serial on Pi 5
      "panic=30"
      # For debugging boot errors
      "debug.shell_on_fail"
    ];

    initrd = {
      includeDefaultModules = false;
      kernelModules = [
        "mmc_block"
      ];
    };

    kernelPackages = pkgs.linuxPackagesFor (
      inputs'.nixos-hardware.packages.rpi5-kernel.override {
        argsOverride = {
          enableCommonConfig = false;
          structuredExtraConfig = with lib.kernel; {
            # Networking support
            AF_RXRPC = no;
            CAIF = no;
            CAN = no;
            HAMRADIO = no;
            KCM = no;
            NFC = no;
            # Device Drivers
            ATA = no;
            COMEDI = no;
            FPGA = no;
            FSI = no;
            GNSS = no;
            GREYBUS = no;
            IIO = no;
            INFINIBAND = no;
            IPACK_BUS = no;
            MCB = no;
            MOST = no;
            NTB = no;
            PARPORT = no;
            PCCARD = no;
            PECI = no;
            RAPIDIO = no;
            SIOX = no;
            SLIMBUS = no;
            USB4 = no;
            VFIO = no;
            # File systems
            AFS_FS = no;
            BCACBEFS_FS = no;
            CEPH_FS = no;
            CODA_FS = no;
            F2FS_FS = no;
            GFS2_FS = no;
            JFS_FS = no;
            MISC_FILESYSTEMS = no;
            NFSD = no;
            NILFS2_FS = no;
            OCFS2_FS = no;
            REISERFS_FS = no;
            XFS_FS = no;
            UNICODE_NORMALIZATION_SELFTEST = no;
            # Kernel hacking
            KUNIT = no;
            NOTIFIER_ERROR_INJECTION = no;
            RUNTIME_TESTING_MENU = no;
            XZ_DEC_TEST = no;
          };
        };
      }
    );
  };

  # Build custom u-boot, nixpkgs currently only builds
  # up to pi4
  nixpkgs.overlays = [
    # Final is the recursive/closure pkgs, prev is the non-recursive pkgs
    (final: prev: {
      # Add a Raspberry Pi 5 u-boot
      ubootRaspberryPi5 = final.buildUBoot {
        defconfig = "rpi_arm64_defconfig";
        extraMeta.platforms = [ "aarch64-linux" ];
        filesToInstall = [ "u-boot.bin" ];
        extraConfig = ''
          CONFIG_BOOTDELAY=0
          CONFIG_EFI_LOADER=n
        '';
      };

      rpiboot =
        final.runCommand "rpiboot-${config.system.nixos.label}"
          {
            nativeBuildInputs = [
              final.dosfstools
              final.e2fsprogs
              final.libfaketime
              final.mtools
              final.util-linux
            ];
          }
          ''
            mkdir "$out"
            cp -r "${prev.rpiboot}"/bin "$out"
            mkdir -p "$out/share/rpiboot/test"
            cp -r \
                "${prev.rpiboot}/share/rpiboot/mass-storage-gadget64/bootfiles.bin" \
                "$out/share/rpiboot/test"
            cat <<EOF >"$out/share/rpiboot/test/config.txt"
            # Load boot.img containing the Linux initramfs for the mass-storage-gadget
            # In signed-boot or secure-boot mode the bootloader checks the
            # RSA signature of the ramdisk. The signature is located in boot.sig
            boot_ramdisk=1
            uart_2ndstage=1
            EOF

            # Populate the files intended for /boot/firmware
            mkdir firmware
            ${config.sdImage.populateFirmwareCommands}
            cp -r firmware "$out"
            ${prev.rpiboot.src}/tools/rpi-make-boot-image -a 64 -d firmware \
                -o "$out/share/rpiboot/test/boot.img"
          '';
    })
  ];

  sdImage = {
    populateFirmwareCommands = ''
      (cd ${pkgs.raspberrypifw}/share/raspberrypi/boot && cp bootcode.bin fixup*.dat start*.elf $NIX_BUILD_TOP/firmware/)

      # Add the config
      cp ${config.hardware.raspberry-pi.configtxt.file} firmware/config.txt

      cp ${config.hardware.deviceTree.package}/broadcom/bcm2712-rpi-*.dtb firmware/
      mkdir firmware/overlays
      cp ${config.hardware.deviceTree.package}/overlays/bcm2712d0.dtbo firmware/overlays

      cp ${pkgs.ubootRaspberryPi5}/u-boot.bin firmware/u-boot-arm64.bin
    '';

    # Use no-device-tree flag (-r) to use the firmware DTBs
    populateRootCommands = ''
      mkdir -p ./files/boot
      ${config.boot.loader.generic-extlinux-compatible.populateCmd} -c ${config.system.build.toplevel} -d ./files/boot -r
    '';
  };
}
