{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    helium-flake = {
      url = "github:oxcl/nix-flake-helium-browser";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-openclaw = {
      url = "github:openclaw/nix-openclaw/e168a3af779276b2484b9bea74e6acc276ca7f43";
    };

    nix-flatpak = {
      url = "github:gmodena/nix-flatpak/440818969ac2cbd77bfe025e884d0aa528991374";
    };

    antigravity-nix = {
      url = "github:jacopone/antigravity-nix";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    # Apple Silicon (mac host). Not following our nixpkgs on purpose: Aurora's
    # binary cache only covers its own pinned nixpkgs, otherwise the kernel
    # and Mesa build locally.
    aurora.url = "github:aurora-silicon/nixos-aurora/main";
  };

  outputs =
    {
      self,
      nixpkgs,
      nixpkgs-unstable,
      home-manager,
      helium-flake,
      nix-flatpak,
      antigravity-nix,
      nix-openclaw,
      aurora,
      ...
    }:
    let
      mkUnstable =
        system:
        import nixpkgs-unstable {
          inherit system;
          config.allowUnfree = true;
        };
    in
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
                isMac = false;
                inherit antigravity-nix;
                pkgsUnstable = mkUnstable "x86_64-linux";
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
                isMac = false;
                inherit antigravity-nix;
                pkgsUnstable = mkUnstable "x86_64-linux";
                openclawPackage = nix-openclaw.packages.x86_64-linux.openclaw;
                openclawGroqPlugin = nix-openclaw.packages.x86_64-linux.openclaw-runtime-plugin-groq;
              };
              home-manager.users.sway = import ./home.nix;
            }
          ];
        };

        # Apple Silicon MacBook running Aurora NixOS (installed with the Aurora
        # installer, "minimal" profile). Uses Aurora's pinned nixpkgs.
        mac = aurora.inputs.nixpkgs.lib.nixosSystem {
          system = "aarch64-linux";
          specialArgs = { inherit helium-flake; };
          modules = [
            aurora.inputs.apple-silicon.nixosModules.default
            aurora.nixosModules.default
            aurora.nixosModules.image
            aurora.nixosModules.installed
            {
              nixpkgs.overlays = [
                aurora.inputs.apple-silicon.overlays.default
                aurora.overlays.default
                (_: prev: {
                  # azure-cli depends on python fabric, which is marked broken in
                  # Aurora's pinned nixpkgs; take it from our nixpkgs instead.
                  inherit (nixpkgs.legacyPackages.aarch64-linux) azure-cli;
                  # Aurora's overlay bumps libinput to 1.32.0 (which added
                  # LIBINPUT_CONFIG_SCROLL_CIRCULAR), tripping -Werror=switch in
                  # sway-unwrapped 1.12's sway/ipc-json.c.
                  sway-unwrapped = prev.sway-unwrapped.overrideAttrs (old: {
                    mesonFlags = (old.mesonFlags or [ ]) ++ [ "-Dwerror=false" ];
                  });
                })
              ];
            }
            ./mac/machine.nix
            ./mac/owner.nix
            ./configuration.nix
            nix-flatpak.nixosModules.nix-flatpak
            home-manager.nixosModules.home-manager
            {
              networking.hostName = "mac";
              aurora.update.flake = "/home/sway/nixos#mac";
              # Speakers unused: no speaker protection daemon or boot-time
              # speaker calibration. The kernel keeps the amps at its safe
              # floor (quiet, not fully silent); headphones/Bluetooth unaffected.
              aurora.speakerguardd.v2.enable = nixpkgs.lib.mkForce false;
              aurora.speakerguardd.upgrade.enable = nixpkgs.lib.mkForce false;
              home-manager.useGlobalPkgs = true;
              home-manager.useUserPackages = true;
              home-manager.users.sway = import ./home.nix;
              home-manager.extraSpecialArgs = {
                isLaptop = true;
                isMac = true;
                inherit antigravity-nix;
                pkgsUnstable = mkUnstable "aarch64-linux";
                openclawPackage = null;
                openclawGroqPlugin = null;
              };
            }
          ];
        };
      };
    };
}
