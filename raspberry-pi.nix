{
  modulesPath,
  config,
  pkgs,
  lib,
  ...
}:
{
  imports = [
    "${modulesPath}/installer/sd-card/sd-image.nix"
  ];

  hardware = {
    # Also include overlays (.dtbo) not just device trees (.dtb)
    deviceTree.filter = "*.dtb*";
    # Set from sd-image.nix but we don't need all the hardware
    enableAllHardware = lib.mkForce false;
    firmware = [
      pkgs.raspberrypiWirelessFirmware
    ];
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
    ];
  };

  # Build custom u-boot, nixpkgs currently only builds
  # up to pi4
  nixpkgs.overlays = [
    # Final is the recursive/closure pkgs, prev is the non-recursive pkgs
    (final: prev: {
      # Add a Raspberry Pi 5 u-boot
      ubootRaspberryPi5 = final.buildUBoot {
        patches = [
          ./patches/u-boot/0001-drivers-net-macb-Fix-moved-header-asm-arch-clk.h.patch
        ];
        defconfig = "rpi_arm64_defconfig";
        extraMeta.platforms = [ "aarch64-linux" ];
        filesToInstall = [ "u-boot.bin" ];
        extraConfig = ''
          CONFIG_BOOTDELAY=0
          CONFIG_EFI_LOADER=n

          CONFIG_MACB=y
          CONFIG_CLK=y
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
    populateFirmwareCommands =
      let
        configTxt = pkgs.writeText "config.txt" ''
          [pi3]
          kernel=u-boot-rpi3.bin

          # Otherwise the serial output will be garbled.
          core_freq=250

          [pi02]
          kernel=u-boot-rpi3.bin

          [pi4]
          kernel=u-boot-rpi4.bin
          enable_gic=1
          armstub=armstub8-gic.bin

          # Otherwise the resolution will be weird in most cases, compared to
          # what the pi3 firmware does by default.
          disable_overscan=1

          # Supported in newer board revisions
          arm_boost=1

          [cm4]
          # Enable host mode on the 2711 built-in XHCI USB controller.
          # This line should be removed if the legacy DWC2 controller is required
          # (e.g. for USB device mode) or if USB support is not required.
          otg_mode=1

          [pi5]
          kernel=u-boot-arm64.bin
          # Probe the PCIe x1 connector even if DET_WAKE is low
          dtparam=pciex1
          # Early boot UART
          enable_rp1_uart=1

          [cm5]
          dtoverlay=bcm2712d0

          [all]
          # Boot in 64-bit mode.
          arm_64bit=1

          # U-Boot needs this to work, regardless of whether UART is actually used or not.
          # Look in arch/arm/mach-bcm283x/Kconfig in the U-Boot tree to see if this is still
          # a requirement in the future.
          enable_uart=1

          # Prevent the firmware from smashing the framebuffer setup done by the mainline kernel
          # when attempting to show low-voltage or overtemperature warnings.
          avoid_warnings=1
        '';
      in
      ''
        (cd ${pkgs.raspberrypifw}/share/raspberrypi/boot && cp bootcode.bin fixup*.dat start*.elf $NIX_BUILD_TOP/firmware/)

        # Add the config
        cp ${configTxt} firmware/config.txt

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
