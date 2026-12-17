{
  config,
  lib,
  pkgs,
  helium-flake,
  ...
}:
let
  isDesktop = config.networking.hostName == "desktop";
  isMac = config.networking.hostName == "mac";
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
    helium-flake.nixosModules.default
    ./flatpak.nix
  ];

  time.timeZone = "Asia/Dubai";
  # The mac host boots through Aurora's GRUB and cannot write EFI variables.
  boot = lib.mkIf (!isMac) {
    loader.systemd-boot.enable = true;
    loader.efi.canTouchEfiVariables = true;
  };

  nix = {
    gc = {
      automatic = true;
      dates = [
        "09:00"
      ];
      options = "--delete-older-than 5d";
    };
    settings.experimental-features = [
      "nix-command"
      "flakes"
    ];
  };

  nixpkgs.config.allowUnfree = true;

  networking = {
    networkmanager = {
      enable = true;
      dns = "systemd-resolved";
    };
  };

  programs = {
    sway = {
      enable = true;
      wrapperFeatures.gtk = true;
      extraPackages = [ ]; # drop default swaylock/swayidle/wmenu; locker is hyprlock
    };
    waybar.enable = false; # managed by home-manager. until toggling this off I had 2 waybars :)
    helium = {
      enable = true;
      policies = {
        "BrowserSignin" = 0;
        "PasswordManagerEnabled" = false;
        "SyncDisabled" = true;
        "HomepageLocation" = "https://youtube.com";
        "DownloadDirectory" = "/home/sway/downloads";
        "ManagedBookmarks" = [
          { toplevel_name = "Managed"; }
          {
            name = "нщгегиу";
            url = "https://youtube.com";
          }
          {
            name = "срфепзе";
            url = "https://chatgpt.com";
          }
          {
            name = "сдфгву";
            url = "https://claude.ai";
          }
          {
            name = "пощпду";
            url = "https://google.com";
          }
          {
            name = "вуузыуул";
            url = "https://chat.deepseek.com";
          }
          {
            name = "пощпду фш";
            url = "https://gemini.google.com/app?hl=ru";
          }
        ];
        "DefaultSearchProviderEnabled" = true;
        "DefaultSearchProviderSearchURL" = "https://www.google.com/search?q={searchTerms}";
        "RestoreOnStartup" = 4;
        "RestoreOnStartupURLs" = [
          "https://youtube.com"
          "https://gemini.google.com/app"
        ];
        "ExtensionInstallForcelist" = [
          "oboonakemofpalcgghocfoadofidjkkk" # keepassxc
          "ponfpcnoihfmfllpaingbgckeeldkhle" # enhancer for youtube
          "dbepggeogbaibhgnhhndojpepiihcmeb" # vimium
          "fcoeoabgfenejglbffodgkkbkcdhcgfn" # claude
          "acmacodkjbdgmoleebolmdjonilkdbch" # rabby wallet
        ];
      };
      flags = [
        "--new-window"
        "--start-maximized"
        "--ozone-platform=wayland"
        (
          if isMac then
            "--enable-features=WaylandWindowDecorations"
          else
            "--enable-features=VaapiVideoDecodeLinuxGL,VaapiVideoDecoder,WaylandWindowDecorations"
        )
      ];
    };
  };

  security.rtkit.enable = true;
  # PAM service for hyprlock; keep fprintAuth off because hyprlock talks to
  # fprintd natively in parallel with PAM password verification.
  security.pam.services.hyprlock.fprintAuth = false;

  services = {
    speechd = {
      enable = false;
    };
    greetd = {
      enable = true;
      settings = {
        default_session = {
          user = "greeter";
          command = "${lib.getExe pkgs.tuigreet} --asterisks --user-menu --user-menu-min-uid 1000 --user-menu-max-uid 1001 --cmd sway";
        };
      };
    };
    onedrive = {
      enable = true;
    };
    pipewire = {
      enable = true;
      alsa.enable = true;
      pulse.enable = true;
      wireplumber = {
        enable = true;
        extraConfig = {
          "10-bluez" = {
            "monitor.bluez.properties" = {
              "bluez5.enable-msbc" = true;
              "bluez5.enable-hw-volume" = true;
            };
          };
          "11-bluetooth-policy" = {
            "wireplumber.settings" = {
              "bluetooth.autoswitch-to-headset-profile" = true;
            };
          };
        };
      };
    };
    power-profiles-daemon = {
      enable = config.networking.hostName == "laptop" || isMac;
    };
    upower = {
      enable = config.networking.hostName == "laptop" || isMac;
    };
    resolved = {
      enable = true;
    };
    gvfs = {
      enable = true;
    };
    dbus = {
      enable = true;
    };
  };

  zramSwap.enable = lib.mkIf isMac true;

  # Avoid crash-looping before interactive `onedrive` login creates refresh_token.
  systemd.user.services."onedrive@".unitConfig.ConditionPathExists = "%h/.config/%i/refresh_token";

  xdg.portal = {
    enable = true;
    wlr.enable = true;
  };

  services.openssh = {
    enable = true;
    openFirewall = false;
  };

  networking.firewall.extraCommands = ''
    iptables -A nixos-fw -p tcp --dport 22 -s 192.168.0.0/16 -j nixos-fw-accept
    iptables -A nixos-fw -p tcp --dport 22 -s 10.0.0.0/8 -j nixos-fw-accept
    iptables -A nixos-fw -p tcp --dport 22 -s 172.16.0.0/12 -j nixos-fw-accept
  '';

  systemd.services.balancio-serve = lib.mkIf isDesktop {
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

  systemd.paths.balancio-serve = lib.mkIf isDesktop {
    description = "Watch Balancio files for changes";
    wantedBy = [ "multi-user.target" ];
    pathConfig.PathChanged = map (name: "${balancioDirectory}/${name}") balancioFiles;
  };

  systemd.services.greetd.serviceConfig = {
    Type = "idle";
    StandardInput = "tty";
    StandardOutput = "tty";
    StandardError = "journal";
    TTYReset = true;
    TTYVHangup = true;
    TTYVTDisallocate = true;
  };

  virtualisation = {
    containers = {
      enable = true;
      registries.settings.unqualified-search-registries = [
        "docker.io"
        "ghcr.io"
        "mirror.gcr.io"
        "quay.io"
        "mcr.microsoft.com"
      ];
    };
    podman = {
      enable = true;
      defaultNetwork.settings.dns_enabled = true;
      dockerCompat = true;
      autoPrune.enable = true;
    };
  };

  users.users.sway = {
    isNormalUser = true;
    extraGroups = [
      "wheel"
      "podman"
      "networkmanager"
      "adbusers"
      "kvm"
    ];
  };

  environment.variables.JAVA_HOME = "${pkgs.jdk17}"; # android studio fix
  system.stateVersion = "26.05";
}
