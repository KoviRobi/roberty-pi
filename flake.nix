{
  description = "Raspberry Pi configuration";

  inputs = {
    flake-parts.url = "github:hercules-ci/flake-parts";
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixos-hardware.url = "github:NixOS/nixos-hardware";
  };

  outputs =
    inputs@{ flake-parts, ... }:
    let
      inherit (inputs.nixpkgs) lib;
    in
    flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [
        # To import an internal flake module: ./other.nix
        # To import an external flake module:
        #   1. Add foo to inputs
        #   2. Add foo as a parameter to the outputs function
        #   3. Add here: foo.flakeModule

      ];
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
        "x86_64-darwin"
      ];
      perSystem =
        {
          config,
          self',
          inputs',
          pkgs,
          system,
          ...
        }:
        {
          # Legacy packages allows free structure, in this case
          # the full NixOS system
          legacyPackages = {
            roberty-pi-system = lib.nixosSystem {
              modules = [
                ./minimal.nix
                ./raspberry-pi.nix
                ./wifi-ap.nix
                {
                  users.users.root.initialPassword = "root";
                  nixpkgs = {
                    buildPlatform = system;
                    hostPlatform = "aarch64-linux";
                  };
                  system = {
                    stateVersion = lib.mkDefault "26.05";
                  };
                }
              ];
              # Allow taking inputs/inputs' (latter is architecture
              # specific) in NixOS module files
              specialArgs = {
                inherit inputs inputs';
              };
            };
          };

          packages = {
            roberty-pi = self'.legacyPackages.roberty-pi-system.config.system.build.toplevel;
          };
        };
      flake = {
        # The usual flake attributes can be defined here, including system-
        # agnostic ones like nixosModule and system-enumerating ones, although
        # those are more easily expressed in perSystem.

      };
    };
}
