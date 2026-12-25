{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    helium-flake = {
      url = "github:oxcl/nix-flake-helium-browser";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    antigravity-nix = {
      url = "github:jacopone/antigravity-nix";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    omp.url = "github:can1357/oh-my-pi";

    # Apple Silicon (mac host). Not following our nixpkgs on purpose: Aurora's
    # binary cache only covers its own pinned nixpkgs, otherwise the kernel
    # and Mesa build locally.
    aurora.url = "github:aurora-silicon/nixos-aurora/channel-testing";
  };

  outputs =
    inputs@{
      nixpkgs,
      nixpkgs-unstable,
      home-manager,
      aurora,
      ...
    }:
    let
      monitors = {
        aoc = "AOC Q32V5CE VSANCJA000111";
        viewsonic = "ViewSonic Corporation VG2709U-2K XSR251000350";
      };

      mkHost =
        {
          hostName,
          system,
          hostModule,
          pkgsInput ? nixpkgs,
          isMac ? false,
        }:
        let
          pkgsUnstable = import nixpkgs-unstable {
            inherit system;
            config.allowUnfree = true;
          };
        in
        pkgsInput.lib.nixosSystem {
          inherit system;
          specialArgs = {
            inherit inputs isMac pkgsUnstable;
          };
          modules = [
            ./configuration.nix
            hostModule
            home-manager.nixosModules.home-manager
            {
              networking.hostName = hostName;
              home-manager = {
                useGlobalPkgs = true;
                useUserPackages = true;
                extraSpecialArgs = {
                  inherit
                    inputs
                    isMac
                    pkgsUnstable
                    monitors
                    ;
                };
                users.sway.imports = [ ./home.nix ];
              };
            }
          ];
        };
    in
    {
      nixosConfigurations = {
        desktop = mkHost {
          hostName = "desktop";
          system = "x86_64-linux";
          hostModule = ./desktop;
        };

        # Apple Silicon MacBook running Aurora NixOS (installed with the Aurora
        # installer, "minimal" profile). Uses Aurora's pinned nixpkgs.
        mac = mkHost {
          hostName = "mac";
          system = "aarch64-linux";
          hostModule = ./mac;
          pkgsInput = aurora.inputs.nixpkgs;
          isMac = true;
        };
      };

      formatter = {
        x86_64-linux = nixpkgs.legacyPackages.x86_64-linux.nixfmt-tree;
        aarch64-linux = nixpkgs.legacyPackages.aarch64-linux.nixfmt-tree;
      };
    };
}
