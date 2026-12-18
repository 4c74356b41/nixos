{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  balancioDirectory = "${config.users.users.sway.home}/personal/balancio";
  balancioFiles = [
    "index.html"
    "finances.json"
    "btc-plan.js"
    "farside-flows.js"
    "btc-history.js"
    "cycle-valuation.js"
  ];
in
{
  imports = [
    ./hardware.nix
    inputs.nix-flatpak.nixosModules.nix-flatpak
  ];

  boot.loader = {
    systemd-boot.enable = true;
    efi.canTouchEfiVariables = true;
  };

  services = {
    tailscale.enable = true;

    flatpak = {
      enable = true;
      packages = [
        "org.telegram.desktop"
        "com.rtosta.zapzap"
        "org.mozilla.thunderbird_esr"
        "com.microsoft.Edge"
      ];
      update = {
        onActivation = true;
        auto = {
          enable = true;
          onCalendar = "daily";
        };
      };
    };
  };

  systemd = {
    # Wait for network before running boot-time Flatpak sync so it doesn't
    # fail once on DNS resolution and wait 60s to retry (unit is on default.target,
    # so it does not delay login/greetd).
    services.flatpak-managed-install = {
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
    };

    services.balancio-serve = {
      description = "Publish Balancio files through Tailscale Serve";
      wantedBy = [ "multi-user.target" ];
      requires = [ "tailscaled.service" ];
      after = [ "tailscaled.service" ];
      unitConfig.RequiresMountsFor = balancioDirectory;
      serviceConfig = {
        Type = "oneshot";
        StateDirectory = "balancio-serve";
        StateDirectoryMode = "0700";
      };
      script = ''
        source=${lib.escapeShellArg balancioDirectory}
        for name in ${lib.escapeShellArgs balancioFiles}; do
          if [ ! -f "$source/$name" ] || [ -L "$source/$name" ]; then
            printf 'Missing regular Balancio file: %s\n' "$source/$name" >&2
            exit 1
          fi
        done

        ${lib.getExe pkgs.rsync} --recursive --times --checksum --delete-excluded \
          ${lib.escapeShellArgs (map (name: "--include=/${name}") balancioFiles)} --exclude='*' \
          -- "$source/" "$STATE_DIRECTORY/"
        ${lib.getExe config.services.tailscale.package} serve --yes --bg --https=443 --set-path=/ "$STATE_DIRECTORY"
      '';
    };

    paths.balancio-serve = {
      description = "Watch Balancio files for changes";
      wantedBy = [ "multi-user.target" ];
      pathConfig.PathChanged = map (name: "${balancioDirectory}/${name}") balancioFiles;
    };
  };

  # Android development
  environment.variables.JAVA_HOME = "${pkgs.jdk17}";

  home-manager.users.sway = {
    imports = [ ../home/openclaw.nix ];
    home.packages = with pkgs; [
      ksnip
      android-tools
      jdk17
    ];
  };
}
