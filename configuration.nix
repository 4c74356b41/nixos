{
  config,
  lib,
  pkgs,
  helium-flake,
  ...
}:
{
  imports = [
    helium-flake.nixosModules.default
    ./flatpak.nix
  ];

  time.timeZone = "Asia/Dubai";
  boot = {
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
          { name = "нщгегиу"; url = "https://youtube.com"; }
          { name = "срфепзе"; url = "https://chatgpt.com"; }
          { name = "сдфгву"; url = "https://claude.ai"; }
          { name = "пощпду"; url = "https://google.com"; }
          { name = "вуузыуул"; url = "https://chat.deepseek.com"; }
          { name = "пощпду фш"; url = "https://gemini.google.com/app?hl=ru"; }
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
          "hipncndjamdcmphkgngojegjblibadbe" # freeplanetvpn
          "ponfpcnoihfmfllpaingbgckeeldkhle" # enhancer for youtube
          "dbepggeogbaibhgnhhndojpepiihcmeb" # vimium
        ];
      };
      flags = [
        "--new-window"
        "--start-maximized"
        "--ozone-platform=wayland"
        "--enable-features=VaapiVideoDecodeLinuxGL,VaapiVideoDecoder,WaylandWindowDecorations"
      ];
    };
  };

  security.rtkit.enable = true;

  services = {
    caddy = lib.mkIf (config.networking.hostName == "desktop") {
      enable = true;
      openFirewall = false;
      enableReload = false;
      globalConfig = "admin off";
      virtualHosts."http://:18420" = {
        listenAddresses = [ "127.0.0.1" ];
        extraConfig = ''
          root * /srv/balancio

          @assets path / /index.html /finances.json /btc-plan.js /farside-flows.js /btc-history.js /cycle-valuation.js
          handle @assets {
            header Cache-Control "private, no-store"
            file_server
          }

          handle {
            respond 404
          }
        '';
      };
    };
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
      enable = config.networking.hostName == "laptop";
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

  xdg.portal = {
    enable = true;
    wlr.enable = true;
  };

  systemd.services.caddy = lib.mkIf (config.networking.hostName == "desktop") {
    serviceConfig.BindReadOnlyPaths = [
      "${config.users.users.sway.home}/personal/balancio:/srv/balancio"
    ];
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
