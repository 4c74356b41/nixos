{
  lib,
  pkgs,
  isMac,
  ...
}:
let
  mod = "Mod4";
  caps = "Mod3";
  menuCommand = lib.getExe pkgs.fuzzel;

  waitForKeepassxc = lib.getExe (
    pkgs.writeShellApplication {
      name = "wait-for-keepassxc";
      runtimeInputs = [
        pkgs.coreutils
        pkgs.curl
        pkgs.systemd
      ];
      text = builtins.readFile ../scripts/wait-for-keepassxc.sh;
    }
  );

  nixosRebuildPopup = pkgs.writeShellScript "nixos-rebuild-popup" ''
    echo "=== nixos-rebuild switch --flake /home/sway/nixos ==="
    if sudo nixos-rebuild switch --flake /home/sway/nixos; then
      echo ""
      echo "=== OK (exit 0) ==="
    else
      rc=$?
      echo ""
      echo "=== FAILED (exit $rc) ==="
    fi
    read -r -p "Press Enter to close..." _
  '';

  screenshotClip = ''grim -g "$(slurp)" - | wl-copy'';
  screenshotSave = ''grim -g "$(slurp)" ~/downloads/ss-$(date +%s).png'';

  kbdBrightnessUp = "exec brightnessctl -d kbd_backlight s +10%";
  kbdBrightnessDown = "exec brightnessctl -d kbd_backlight s 10%-";

  windowSwitcher = pkgs.writeShellScript "sway-window-switcher" ''
    id="$(
      swaymsg -t get_tree \
        | ${lib.getExe pkgs.jq} -r '
            .. | objects
            | select(.type? == "workspace") as $ws
            | $ws | .. | objects
            | select(.type? == "con" or .type? == "floating_con")
            | select(.pid? != null and .name? != null)
            | "\(.id)\t[\($ws.name)] \(.app_id // .window_properties.class // "?") — \(.name)"
          ' \
        | ${menuCommand} --dmenu --with-nth=2 --match-nth=2 --accept-nth=1 --prompt='Window: '
    )" || exit 0
    [ -n "$id" ] && exec swaymsg "[con_id=$id] focus"
  '';

  mkHyprlockLabel =
    {
      text,
      font_size,
      position,
    }:
    {
      monitor = "";
      color = "rgb(0, 0, 0)";
      font_family = "JetBrainsMono Nerd Font";
      halign = "center";
      valign = "center";
      inherit text font_size position;
    };

  assignWorkspaces =
    output: workspaces:
    map (ws: {
      workspace = toString ws;
      inherit output;
    }) workspaces;

  mkWorkspaceBinds =
    prefix: bindings:
    lib.concatMapAttrs (key: ws: {
      "${prefix}+${key}" = "workspace number ${toString ws}";
      "${prefix}+Shift+${key}" = "move container to workspace number ${toString ws}";
    }) bindings;

  aocDesc = "AOC Q32V5CE VSANCJA000111";
  viewsonicDesc = "ViewSonic Corporation VG2709U-2K XSR251000350";

  swayLayout = pkgs.writeShellScript "sway-layout" ''
    set -euo pipefail
    mode="''${1:-dual}"

    outputs_json="$(swaymsg -t get_outputs)"

    find_output_by_desc() {
      ${pkgs.jq}/bin/jq -r --arg d "$1" '.[] | select(.active and (.make + " " + .model + " " + .serial) == $d) | .name' <<<"$outputs_json" | head -n1
    }

    find_first_external() {
      ${pkgs.jq}/bin/jq -r '.[] | select(.active and .name != "eDP-1") | .name' <<<"$outputs_json" | head -n1
    }

    ws_json="$(swaymsg -t get_workspaces)"
    moved=0

    assign_ws() {
      local ws="$1"
      shift
      local primary="$1"
      swaymsg "workspace \"$ws\" output $*" >/dev/null 2>&1 || true
      local cur_output
      cur_output="$(${pkgs.jq}/bin/jq -r --arg n "$ws" '.[] | select(.num == ($n | tonumber)) | .output' <<<"$ws_json")"
      if [ -n "$cur_output" ] && [ "$cur_output" != "$primary" ]; then
        swaymsg "[workspace=\"$ws\"] move workspace to output $primary" >/dev/null 2>&1 || true
        moved=1
      fi
    }

    case "$mode" in
      single)
        for ws in 1 2 3 4 5 6 7 8 9 10 11 12; do
          assign_ws "$ws" eDP-1
        done
        ;;
      dual)
        ext="$(find_first_external)"
        if [ -z "$ext" ]; then
          exit 0
        fi
        for ws in 1 2 3 4 5 6; do
          assign_ws "$ws" eDP-1 "$ext"
        done
        for ws in 7 8 9 10 11 12; do
          assign_ws "$ws" "$ext" eDP-1
        done
        ;;
      triple)
        aoc="$(find_output_by_desc "${aocDesc}")"
        viewsonic="$(find_output_by_desc "${viewsonicDesc}")"
        if [ -z "$aoc" ] || [ -z "$viewsonic" ]; then
          exit 0
        fi
        # Laptop: tg/zapzap (2), keepass/aerc (3), ksnip (4), plus 5-6
        for ws in 2 3 4 5 6; do
          assign_ws "$ws" eDP-1 "$viewsonic" "$aoc"
        done
        # 3rd screen (ViewSonic, right): terminals (1) and VS Code (7)
        for ws in 1 7; do
          assign_ws "$ws" "$viewsonic" "$aoc" eDP-1
        done
        # 2nd screen (AOC, left): browsers (8, 9) and 10-12
        for ws in 8 9 10 11 12; do
          assign_ws "$ws" "$aoc" "$viewsonic" eDP-1
        done
        ;;
      desktop-single)
        primary="$(${pkgs.jq}/bin/jq -r '.[] | select(.active) | .name' <<<"$outputs_json" | head -n1)"
        [ -n "$primary" ] || exit 0
        for ws in 1 2 3 4 5 6 7 8 9 10 11 12; do
          assign_ws "$ws" "$primary"
        done
        ;;
      desktop-dual)
        aoc="$(find_output_by_desc "${aocDesc}")"
        viewsonic="$(find_output_by_desc "${viewsonicDesc}")"
        if [ -z "$aoc" ] || [ -z "$viewsonic" ]; then
          exit 0
        fi
        for ws in 1 2 3 4 5 6; do
          assign_ws "$ws" "$viewsonic" "$aoc"
        done
        for ws in 7 8 9 10 11 12; do
          assign_ws "$ws" "$aoc" "$viewsonic"
        done
        ;;
    esac

    if [ "$moved" -eq 1 ]; then
      while IFS= read -r ws_name; do
        [ -n "$ws_name" ] && swaymsg "workspace \"$ws_name\"" >/dev/null 2>&1 || true
      done < <(${pkgs.jq}/bin/jq -r '.[] | select(.visible) | .name' <<<"$ws_json")
      focused_ws="$(${pkgs.jq}/bin/jq -r '.[] | select(.focused) | .name' <<<"$ws_json")"
      [ -n "$focused_ws" ] && swaymsg "workspace \"$focused_ws\"" >/dev/null 2>&1 || true
    fi
  '';
in
{
  programs.hyprlock = {
    enable = true;
    settings = {
      general = {
        hide_cursor = true;
        ignore_empty_input = true;
      };

      auth = {
        pam = {
          enabled = true;
          module = "hyprlock";
        };
        fingerprint = {
          enabled = isMac;
          ready_message = "Touch ID ready";
          present_message = "Scanning...";
          retry_delay = 250;
        };
      };

      background = [
        {
          monitor = "";
          color = "rgb(163, 163, 163)";
        }
      ];

      input-field = [
        {
          monitor = "";
          size = "260, 50";
          outline_thickness = 3;
          dots_size = 0.25;
          dots_spacing = 0.2;
          dots_center = true;
          outer_color = "rgb(0, 0, 255)";
          inner_color = "rgb(0, 0, 0)";
          font_color = "rgb(255, 255, 255)";
          fade_on_empty = false;
          placeholder_text = if isMac then "Password or Touch ID" else "Password";
          fail_text = "$FAIL ($ATTEMPTS)";
          position = "0, -60";
          halign = "center";
          valign = "center";
        }
      ];

      label = [
        (mkHyprlockLabel {
          text = "$TIME";
          font_size = 64;
          position = "0, 120";
        })
        (mkHyprlockLabel {
          text = ''cmd[update:60000] date +"%Y-%m-%d"'';
          font_size = 20;
          position = "0, 55";
        })
        (mkHyprlockLabel {
          text = "$LAYOUT";
          font_size = 16;
          position = "0, -125";
        })
      ]
      ++ lib.optional isMac (mkHyprlockLabel {
        text = "$FPRINTPROMPT";
        font_size = 14;
        position = "0, -155";
      });
    };
  };

  wayland.windowManager.sway = {
    enable = true;
    package = null;
    config = {
      modifier = mod;
      terminal = "foot";
      menu = menuCommand;
      window.border = 1;
      floating.border = 1;

      colors.focused = {
        border = "#ff4359";
        background = "#942537";
        text = "#fff2f4";
        indicator = "#ff6b7b";
        childBorder = "#ff4359";
      };

      window.commands = [
        {
          criteria.app_id = "^(code|helium|chromium(-browser)?)$";
          command = "border normal 5";
        }
      ];

      output =
        lib.optionalAttrs isMac {
          "Unknown-1" = {
            scale = "2";
          };
          "eDP-1" = {
            scale = "2";
            adaptive_sync = "on";
          };
        }
        // {
          "*" = {
            bg = "#000000 solid_color";
          };
        };

      bars = [ ];

      startup =
        map (cmd: { command = cmd; }) [
          "keepassxc"
          "foot"
          "foot"
          "Telegram"
          "zapzap"
          "ksnip"
          "${waitForKeepassxc} --wait-network chromium"
          "${waitForKeepassxc} --wait-network helium"
          "copyq --start-server"
          "${waitForKeepassxc} --wait-keypass foot --app-id=aerc -T aerc aerc"
          "${waitForKeepassxc} --wait-keypass code"
        ]
        ++ [
          {
            command = "kanshictl reload || true";
            always = true;
          }
        ];

      input = {
        "type:keyboard" = {
          xkb_layout = "us,ru";
          xkb_options = "grp:win_space_toggle,caps:hyper,lv3:menu_switch";
        };
        "type:pointer" = {
          left_handed = "enabled";
          accel_profile = "flat";
          pointer_accel = "0";
          natural_scroll = "disabled";
          scroll_method = "none";
          middle_emulation = "disabled";
        };
        "type:touchpad" = {
          tap = "enabled";
          natural_scroll = "enabled";
          accel_profile = "adaptive";
          left_handed = "enabled";
        };
      };

      workspaceOutputAssign =
        if isMac then
          # Triple-monitor priorities (ViewSonic right = foot 1 + VS Code 7,
          # AOC left = browsers 8-12, eDP-1 = 2-6); falls back cleanly in dual/single.
          (assignWorkspaces [
            viewsonicDesc
            "eDP-1"
            "DP-1"
            "DP-2"
            "HDMI-A-1"
          ] [ 1 ])
          ++ (assignWorkspaces [
            "eDP-1"
            viewsonicDesc
            aocDesc
            "DP-1"
            "DP-2"
            "HDMI-A-1"
          ] (lib.range 2 6))
          ++ (assignWorkspaces [
            viewsonicDesc
            aocDesc
            "DP-1"
            "DP-2"
            "HDMI-A-1"
            "eDP-1"
          ] [ 7 ])
          ++ (assignWorkspaces [
            aocDesc
            "DP-1"
            "DP-2"
            "HDMI-A-1"
            "eDP-1"
          ] (lib.range 8 12))
        else
          (assignWorkspaces [ viewsonicDesc "DP-7" aocDesc "HDMI-A-1" ] (lib.range 1 6)) # Win + nav (Right)
          ++ (assignWorkspaces [ aocDesc "HDMI-A-1" viewsonicDesc "DP-7" ] (lib.range 7 12)); # Caps + nav (Left)

      assigns =
        lib.mapAttrs
          (
            _:
            map (app_id: {
              inherit app_id;
            })
          )
          {
            # First monitor (Win + nav, workspaces 1-6):
            "1" = [ "foot" ];
            "2" = [
              "org.telegram.desktop"
              "com.rtosta.zapzap"
              "zapzap"
            ];
            "3" = [
              "org.keepassxc.KeePassXC"
              "aerc"
            ];
            "4" = [ "org.ksnip.ksnip" ];

            # Second monitor (Caps + nav, workspaces 7-12):
            "7" = [ "code" ];
            "8" = [ "helium" ];
            "9" = [
              "chromium-browser"
              "chromium"
            ];
          };

      floating.criteria = [
        { app_id = "com.github.hluk.copyq"; }
        { app_id = "polkit-gnome-authentication-agent-1"; }
        { app_id = "wifitui"; }
        { app_id = "bluetui"; }
        { app_id = "nixos-rebuild"; }
      ];

      bindkeysToCode = true;
      keybindings = {
        "${caps}+F6" = "exec rfkill toggle bluetooth";
        "Alt+F4" = "kill";
        "${mod}+Shift+c" = "reload";
        "${mod}+Tab" = "workspace next";
        "${mod}+v" = "exec copyq show";
        "${mod}+d" = "exec ${menuCommand}";
        "${mod}+l" = "exec hyprlock";
        "${mod}+Shift+s" = "exec ${screenshotClip}";
        "${caps}+Shift+s" = "exec ${screenshotSave}";
        "${mod}+p" = "exec curl -s ipinfo.io/ip | wl-copy";
        "${mod}+Return" = "exec foot agy agentview";
        "${mod}+Shift+a" = "exec foot --app-id=nixos-rebuild -T nixos-rebuild ${nixosRebuildPopup}";
        "${mod}+q" = "exec thunar";
        "${mod}+Left" = "focus left";
        "${mod}+Down" = "focus down";
        "${mod}+Up" = "focus up";
        "${mod}+Right" = "focus right";
        "${mod}+Shift+Left" = "move left";
        "${mod}+Shift+Down" = "move down";
        "${mod}+Shift+Up" = "move up";
        "${mod}+Shift+Right" = "move right";
        "${mod}+s" = "layout stacking";
        "${mod}+w" = "layout tabbed";
        "${mod}+e" = "layout toggle split";
        "${mod}+f" = "fullscreen";
        "${mod}+Shift+space" = "floating toggle";
        "${mod}+a" = "focus parent";
        "${mod}+Shift+minus" = "move scratchpad";
        "${mod}+minus" = "scratchpad show";
        "${mod}+r" = "mode resize";
        "XF86AudioRaiseVolume" = "exec sh -c 'wpctl set-mute @DEFAULT_AUDIO_SINK@ 0 && wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.05+'";
        "XF86AudioLowerVolume" = "exec wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.05-";
        "XF86AudioMute" = "exec wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle";
        "XF86AudioPlay" = "exec playerctl play-pause";
        "XF86AudioPrev" = "exec playerctl previous";
        "XF86AudioNext" = "exec playerctl next";
      }
      # Win (Mod4) + nav: first monitor, workspaces 1-6
      // mkWorkspaceBinds mod {
        Prior = 1;
        Next = 2;
        Home = 3;
        End = 4;
        Insert = 5;
        Delete = 6;
      }
      # Caps (Hyper/Mod3) + nav: second monitor, workspaces 7-12
      // mkWorkspaceBinds caps {
        Prior = 7;
        Next = 8;
        Home = 9;
        End = 10;
        Insert = 11;
        Delete = 12;
      }
      # Menu (lv3 -> Mod5) + nav: backup workspace bindings
      // mkWorkspaceBinds "Mod5" {
        Prior = 1;
        Home = 2;
        Insert = 3;
        Next = 7;
        End = 8;
        Delete = 9;
      }
      # Shared keyboard-agnostic workspace & media/window binds (keeps Mod4+Space free for XKB US/RU toggle).
      // {
        "${mod}+m" = "focus mode_toggle";
        "${caps}+F3" = "exec ${windowSwitcher}";
        "${caps}+F4" = "exec ${menuCommand}";
        "${caps}+F5" = "exec wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle";
        "${caps}+F7" = "exec playerctl previous";
        "${caps}+F8" = "exec playerctl play-pause";
        "${caps}+F9" = "exec playerctl next";
        "${caps}+F10" = "exec wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle";
        "${caps}+F11" = "exec wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.05-";
        "${caps}+F12" = "exec sh -c 'wpctl set-mute @DEFAULT_AUDIO_SINK@ 0 && wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.05+'";
      }
      // mkWorkspaceBinds mod {
        "1" = 1;
        "2" = 2;
        "3" = 3;
        "4" = 4;
        "5" = 5;
        "6" = 6;
        "7" = 7;
        "8" = 8;
        "9" = 9;
        "0" = 10;
      }
      // mkWorkspaceBinds caps {
        q = 7;
        w = 8;
        e = 9;
        r = 10;
        t = 11;
        y = 12;
      }
      // lib.optionalAttrs (!isMac) {
        "${mod}+Shift+F12" = "exec systemctl poweroff";
        "${mod}+Shift+F11" = "exec systemctl reboot";
        "${mod}+Shift+F10" = "exec systemctl suspend";
      }
      // lib.optionalAttrs isMac {
        # Display & keyboard backlight
        "XF86MonBrightnessUp" = "exec brightnessctl -c backlight s +10%";
        "XF86MonBrightnessDown" = "exec brightnessctl -c backlight s 10%-";
        "XF86KbdBrightnessUp" = kbdBrightnessUp;
        "XF86KbdBrightnessDown" = kbdBrightnessDown;
        "Shift+XF86MonBrightnessUp" = kbdBrightnessUp;
        "Shift+XF86MonBrightnessDown" = kbdBrightnessDown;
        "${caps}+F1" = "exec brightnessctl -c backlight s 10%-";
        "${caps}+F2" = "exec brightnessctl -c backlight s +10%";
        # Power button is remapped to KEY_DELETE in mac/default.nix; ignore raw XF86PowerOff in live sessions.
        "XF86PowerOff" = "nop";
      };

      modes.resize = {
        Left = "resize shrink width 10px";
        Down = "resize grow height 10px";
        Up = "resize shrink height 10px";
        Right = "resize grow width 10px";
        Return = "mode default";
        Escape = "mode default";
      };
    };
    extraConfig = lib.optionalString isMac ''
      bindswitch --locked lid:on output * dpms off
      bindswitch --locked lid:off output * dpms on
      bindgesture {
        swipe:4:left exec ${screenshotClip}
        swipe:4:right exec ${screenshotSave}
        swipe:4:up exec systemctl reboot
        swipe:4:down exec systemctl poweroff
      }
    '';
  };

  # Automatically reload running Sway sessions whenever ~/.config/sway/config
  # changes during nixos-rebuild switch (safe no-op if Sway is not running).
  xdg.configFile."sway/config".onChange = ''
    for sock in "/run/user/$(${lib.getExe' pkgs.coreutils "id"} -u)"/sway-ipc.*.sock; do
      [ -S "$sock" ] || continue
      SWAYSOCK="$sock" ${lib.getExe' pkgs.sway "swaymsg"} reload >/dev/null 2>&1 || true
    done
  '';

  services.kanshi = {
    enable = true;
    systemdTarget = "sway-session.target";
    settings =
      if isMac then
        [
          {
            profile = {
              name = "undocked";
              outputs = [
                {
                  criteria = "eDP-1";
                  status = "enable";
                  scale = 2.0;
                  position = "0,0";
                }
              ];
              exec = [ "${swayLayout} single" ];
            };
          }
          {
            profile = {
              name = "docked-dual";
              outputs = [
                {
                  criteria = "*";
                  status = "enable";
                  position = "0,0";
                }
                {
                  criteria = "eDP-1";
                  status = "enable";
                  scale = 2.0;
                  position = "524,1440";
                }
              ];
              exec = [ "${swayLayout} dual" ];
            };
          }
          {
            profile = {
              name = "docked-triple";
              outputs = [
                {
                  criteria = aocDesc;
                  status = "enable";
                  mode = "2560x1440@74.994Hz";
                  scale = 1.0;
                  position = "0,0";
                }
                {
                  criteria = viewsonicDesc;
                  status = "enable";
                  mode = "2560x1440@74.999Hz";
                  scale = 1.0;
                  position = "2560,0";
                }
                {
                  criteria = "eDP-1";
                  status = "enable";
                  scale = 2.0;
                  position = "1804,1440";
                }
              ];
              exec = [ "${swayLayout} triple" ];
            };
          }
        ]
      else
        [
          {
            profile = {
              name = "desktop-dual";
              outputs = [
                {
                  criteria = aocDesc;
                  status = "enable";
                  mode = "2560x1440@74.994Hz";
                  scale = 1.0;
                  position = "0,0";
                }
                {
                  criteria = viewsonicDesc;
                  status = "enable";
                  mode = "2560x1440@74.999Hz";
                  scale = 1.0;
                  position = "2560,0";
                }
              ];
              exec = [ "${swayLayout} desktop-dual" ];
            };
          }
          {
            profile = {
              name = "desktop-single";
              outputs = [
                {
                  criteria = "*";
                  status = "enable";
                  position = "0,0";
                }
              ];
              exec = [ "${swayLayout} desktop-single" ];
            };
          }
        ];
  };
}
