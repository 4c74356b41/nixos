{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    inputs.helium-flake.nixosModules.default
  ];

  time.timeZone = "Asia/Dubai";
  documentation.nixos.enable = false;

  nix = {
    gc = {
      automatic = true;
      dates = [
        "09:00"
      ];
      options = "--delete-older-than 5d";
    };
    settings = {
      auto-optimise-store = true;
      experimental-features = [
        "nix-command"
        "flakes"
      ];
    };
  };

  nixpkgs = {
    config.allowUnfree = true;
    overlays = [
      (_: prev: {
        # PowerShell on Linux reads syslog LogLevel/ScriptBlockLogging only from
        # $PSHOME/powershell.config.json, ignoring ~/.config/powershell/.
        powershell = prev.powershell.overrideAttrs (old: {
          postInstall = (old.postInstall or "") + ''
            cat > "$out/share/powershell/powershell.config.json" <<'EOF'
            {
              "LogLevel": "error",
              "PowerShellPolicies": {
                "ScriptBlockLogging": {
                  "EnableScriptBlockLogging": false
                }
              }
            }
            EOF
          '';
        });
      })
    ];
  };

  networking = {
    enableIPv6 = false;
    networkmanager = {
      enable = true;
      dns = "systemd-resolved";
      dispatcherScripts = lib.optional (!config.networking.enableIPv6) {
        type = "basic";
        source = pkgs.writeShellScript "nm-disable-ipv6" ''
          iface="''${1:-}"
          action="''${2:-}"
          [ "$action" = "up" ] && [ -n "''${CONNECTION_UUID:-}" ] && [ "$iface" != "lo" ] || exit 0
          nmcli="${lib.getExe' config.networking.networkmanager.package "nmcli"}"
          method="$("$nmcli" -g ipv6.method connection show "$CONNECTION_UUID" 2>/dev/null || true)"
          if [ "$method" != "disabled" ] && [ "$method" != "ignore" ]; then
            "$nmcli" connection modify "$CONNECTION_UUID" ipv6.method disabled
            "$nmcli" device reapply "$iface" 2>/dev/null || true
          fi
        '';
      };
    };
    nftables.enable = true;
    firewall.extraInputRules = ''
      ip saddr { 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16 } tcp dport 22 accept
    '';
  };

  programs = {
    ssh.startAgent = true;
    sway = {
      enable = true;
      wrapperFeatures.gtk = true;
      extraPackages = [ ]; # drop default swaylock/swayidle/wmenu; locker is hyprlock
    };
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
          "dbepggeogbaibhgnhhndojpepiihcmeb" # vimium
          "acmacodkjbdgmoleebolmdjonilkdbch" # rabby wallet
        ];
        "CookiesAllowedForUrls" = [
          "[*.]google.com"
          "[*.]accounts.google.com"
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
    pipewire =
      let
        pkgsUnstable = inputs.nixpkgs-unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system};
      in
      {
        enable = true;
        package = pkgsUnstable.pipewire;
        alsa.enable = true;
        pulse.enable = true;
        wireplumber = {
          enable = true;
          package = pkgsUnstable.wireplumber;
          extraConfig = {
            "10-bluez" = {
              "monitor.bluez.properties" = {
                # TODO: revert enable-msbc=false once A2DP<->HFP drop root cause is captured via btmon (CVSD still drops on btcentauri_t6050)
                "bluez5.enable-msbc" = false;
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
      settings = {
        PermitRootLogin = "no";
        KbdInteractiveAuthentication = false;
        PasswordAuthentication = false;
      };
    };
  };

  systemd = {
    # Avoid crash-looping before interactive `onedrive` login creates refresh_token.
    user.services."onedrive@".unitConfig.ConditionPathExists = "%h/.config/%i/refresh_token";

    services = {
      greetd.serviceConfig = {
        Type = "idle";
        StandardInput = "tty";
        StandardOutput = "tty";
        StandardError = "journal";
        TTYReset = true;
        TTYVHangup = true;
        TTYVTDisallocate = true;
      };

      networkmanager-disable-ipv6 = lib.mkIf (!config.networking.enableIPv6) {
        description = "Disable IPv6 on saved NetworkManager profiles";
        wantedBy = [ "multi-user.target" ];
        after = [ "NetworkManager.service" ];
        requires = [ "NetworkManager.service" ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
        };
        script = ''
          nmcli="${lib.getExe' config.networking.networkmanager.package "nmcli"}"
          "$nmcli" -t -f UUID,TYPE connection show | while IFS=: read -r uuid type; do
            [ -z "$uuid" ] || [ "$type" = "loopback" ] && continue
            method="$("$nmcli" -g ipv6.method connection show "$uuid" 2>/dev/null || true)"
            if [ "$method" != "disabled" ] && [ "$method" != "ignore" ]; then
              "$nmcli" connection modify "$uuid" ipv6.method disabled
            fi
          done
          "$nmcli" -t -f DEVICE,STATE device status | while IFS=: read -r dev state; do
            [ -z "$dev" ] || [ "$dev" = "lo" ] || [ "$state" != "connected" ] && continue
            "$nmcli" device reapply "$dev" 2>/dev/null || true
          done
        '';
      };

      # Before greetd / user sessions stop during shutdown, ask Sway to close
      # GUI windows cleanly so browsers/apps save session state without
      # "didn't shut down properly" banners.
      # Never restart/stop on nixos-rebuild switch, and guard ExecStop on actual
      # system shutdown so rebuilding never kills live Sway workspaces.
      graceful-sway-shutdown = {
        description = "Gracefully close Sway windows before shutdown";
        wantedBy = [ "multi-user.target" ];
        after = [
          "greetd.service"
          "systemd-user-sessions.service"
          "user.slice"
        ];
        restartIfChanged = false;
        stopIfChanged = false;
        path = [
          pkgs.sway
          pkgs.coreutils
          pkgs.procps
        ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          TimeoutStopSec = "15s";
          ExecStart = "${lib.getExe' pkgs.coreutils "true"}";
          ExecStop = pkgs.writeShellScript "graceful-sway-stop" ''
            state="$(${lib.getExe' config.systemd.package "systemctl"} is-system-running 2>/dev/null || true)"
            [ "$state" = "stopping" ] || exit 0
            for sock in /run/user/*/sway-ipc.*.sock; do
              [ -S "$sock" ] || continue
              SWAYSOCK="$sock" swaymsg '[app_id=.*] kill; [class=.*] kill' >/dev/null 2>&1 || true
            done
            # Wait for browsers to finish flushing session state ("exit_type": "Normal")
            # before user.slice / session scopes receive SIGTERM.
            for _ in $(seq 1 40); do
              pgrep '(^|\.)(helium|chromium|chrome)' >/dev/null 2>&1 || break
              sleep 0.2
            done
          '';
        };
      };
    };
  };

  zramSwap = {
    enable = true;
    memoryPercent = 60;
    memoryMax = 16 * 1024 * 1024 * 1024;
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
      "kvm"
    ];
  };

  system.stateVersion = "26.05";
}
