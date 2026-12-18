{
  inputs,
  isMac,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    inputs.helium-flake.nixosModules.default
  ];

  time.timeZone = "Asia/Dubai";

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
    firewall.extraCommands = ''
      iptables -A nixos-fw -p tcp --dport 22 -s 192.168.0.0/16 -j nixos-fw-accept
      iptables -A nixos-fw -p tcp --dport 22 -s 10.0.0.0/8 -j nixos-fw-accept
      iptables -A nixos-fw -p tcp --dport 22 -s 172.16.0.0/12 -j nixos-fw-accept
    '';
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
        "--enable-features=${
          lib.concatStringsSep "," (
            lib.optionals (!isMac) [
              "VaapiVideoDecodeLinuxGL"
              "VaapiVideoDecoder"
            ]
            ++ [ "WaylandWindowDecorations" ]
          )
        }"
      ];
    };
  };

  security = {
    rtkit.enable = true;
    # PAM service for hyprlock; keep fprintAuth off because hyprlock talks to
    # fprintd natively in parallel with PAM password verification.
    pam.services.hyprlock.fprintAuth = false;
  };

  services = {
    speechd.enable = false;
    greetd = {
      enable = true;
      settings.default_session = {
        user = "greeter";
        command = "${lib.getExe pkgs.tuigreet} --asterisks --user-menu --user-menu-min-uid 1000 --user-menu-max-uid 1001 --cmd sway";
      };
    };
    onedrive.enable = true;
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
    resolved.enable = true;
    gvfs.enable = true;
    dbus.enable = true;
    openssh = {
      enable = true;
      openFirewall = false;
    };
  };

  systemd = {
    # Avoid crash-looping before interactive `onedrive` login creates refresh_token.
    user.services."onedrive@".unitConfig.ConditionPathExists = "%h/.config/%i/refresh_token";

    services.greetd.serviceConfig = {
      Type = "idle";
      StandardInput = "tty";
      StandardOutput = "tty";
      StandardError = "journal";
      TTYReset = true;
      TTYVHangup = true;
      TTYVTDisallocate = true;
    };
  };

  xdg.portal = {
    enable = true;
    wlr.enable = true;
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

  system.stateVersion = "26.05";
}
