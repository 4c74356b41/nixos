{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager/bf9ce9fec78f95f374e8dd3b503863a3ec128ebe";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    helium-flake = {
      url = "github:oxcl/nix-flake-helium-browser";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-openclaw.url = "github:openclaw/nix-openclaw/e168a3af779276b2484b9bea74e6acc276ca7f43";

    nix-flatpak = {
      url = "github:gmodena/nix-flatpak/440818969ac2cbd77bfe025e884d0aa528991374";
    };

    antigravity-nix = {
      url = "github:jacopone/antigravity-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      home-manager,
      helium-flake,
      nix-flatpak,
      antigravity-nix,
      nix-openclaw,
      ...
    }:
    {
      nixosConfigurations = {
        laptop = nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          specialArgs = { inherit helium-flake; };
          modules = [
            ./configuration.nix
            ./laptop/hardware.nix
            nix-flatpak.nixosModules.nix-flatpak
            home-manager.nixosModules.home-manager
            {
              networking.hostName = "laptop";
              home-manager.useGlobalPkgs = true;
              home-manager.useUserPackages = true;
              home-manager.users.sway = import ./home.nix;
              home-manager.extraSpecialArgs = {
                isLaptop = true;
                inherit antigravity-nix;
                openclawPackage = null;
                openclawGroqPlugin = null;
              };
            }
          ];
        };

        desktop = nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          specialArgs = { inherit helium-flake; };
          modules = [
            ./configuration.nix
            ./desktop/hardware.nix
            nix-flatpak.nixosModules.nix-flatpak
            home-manager.nixosModules.home-manager
            {
              networking.hostName = "desktop";
              services.tailscale.enable = true;
              home-manager.useGlobalPkgs = true;
              home-manager.useUserPackages = true;
              home-manager.extraSpecialArgs = {
                isLaptop = false;
                inherit antigravity-nix;
                openclawPackage = nix-openclaw.packages.x86_64-linux.openclaw;
                openclawGroqPlugin = nix-openclaw.packages.x86_64-linux.openclaw-runtime-plugin-groq;
              };
              home-manager.users.sway = import ./home.nix;
            }
          ];
        };
      };
    };
}
