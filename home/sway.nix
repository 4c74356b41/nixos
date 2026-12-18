{
  lib,
  isMac,
  ...
}:
let
  mod = "Mod4";
  caps = "Mod3";
  menuCommand = "rofi -show combi -combi-modes drun,run -modes combi";

  gracefulPower =
    action: "sh -c 'swaymsg \"[app_id=.*] kill; [class=.*] kill\"; sleep 1.5; systemctl ${action}'";
  screenshotClip = ''grim -g "$(slurp)" - | wl-copy'';
  screenshotSave = ''grim -g "$(slurp)" ~/downloads/ss-$(date +%s).png'';

  kbdBrightnessUp = "exec brightnessctl -d kbd_backlight s +10%";
  kbdBrightnessDown = "exec brightnessctl -d kbd_backlight s 10%-";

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
          criteria.app_id = "^(code|helium|microsoft-edge)$";
          command = "border normal 5";
        }
      ];

      output =
        (
          if isMac then
            {
              "Unknown-1" = {
                scale = "2";
              };
              "eDP-1" = {
                scale = "2";
                adaptive_sync = "on";
              };
            }
          else
            # UAE dual-monitor setup (HDMI-A-1 left, DP-7 right):
            {
              "HDMI-A-1" = {
                mode = "2560x1440@74.968Hz";
                position = "0,0";
              };
              "DP-7" = {
                mode = "2560x1440@74.999Hz";
                position = "2560,0";
              };
            }
        )
        // {
          "*" = {
            bg = "#000000 solid_color";
          };
        };

      bars = [ ];

      startup = map (cmd: { command = cmd; }) (
        [
          "foot"
          "foot"
          "code"
        ]
        ++ (
          if isMac then
            [
              "Telegram"
              "zapzap"
              "chromium"
            ]
          else
            [
              "flatpak run org.telegram.desktop"
              "flatpak run com.rtosta.zapzap"
              "flatpak run org.mozilla.thunderbird_esr"
              "exec flatpak run --socket=wayland --socket=pulseaudio com.microsoft.Edge --ozone-platform-hint=wayland --enable-features=VaapiVideoDecodeLinuxGL,VaapiVideoDecoder,WaylandWindowDecorations --ignore-gpu-blocklist --enable-gpu-rasterization --enable-zero-copy"
            ]
        )
        ++ [
          "keepassxc"
          "ksnip"
          "helium"
          "copyq --start-server"
        ]
      );

      input = {
        "type:keyboard" = {
          xkb_layout = "us,ru";
          xkb_options =
            if isMac then
              "grp:win_space_toggle,caps:hyper"
            else
              "grp:win_space_toggle,caps:hyper,lv3:menu_switch";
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
          (assignWorkspaces [
            "eDP-1"
            "DP-1"
            "DP-2"
            "HDMI-A-1"
          ] (lib.range 1 6))
          ++ (assignWorkspaces [
            "DP-1"
            "DP-2"
            "HDMI-A-1"
            "eDP-1"
          ] (lib.range 7 12))
        else
          (assignWorkspaces "DP-7" (lib.range 1 6)) # Win + nav (Right)
          ++ (assignWorkspaces "HDMI-A-1" (lib.range 7 12)); # Caps + nav (Left)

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
              "org.mozilla.thunderbird_esr"
              "aerc"
            ];
            "4" = [ "org.ksnip.ksnip" ];

            # Second monitor (Caps + nav, workspaces 7-12):
            "7" = [ "code" ];
            "8" = [ "helium" ];
            "9" = [
              "microsoft-edge"
              "chromium-browser"
              "chromium"
            ];
            "10" = [ "org.gnome.Boxes" ];
          };

      floating.criteria = [
        { app_id = "com.github.hluk.copyq"; }
      ]
      ++ lib.optional isMac { app_id = ".*hyprpolkitagent"; };

      bindkeysToCode = true;
      keybindings = {
        "${mod}+Shift+F12" = "exec ${gracefulPower "poweroff"}";
        "${mod}+Shift+F11" = "exec ${gracefulPower "reboot"}";
        "${mod}+Shift+F10" = if isMac then "exec ${gracefulPower "poweroff"}" else "exec systemctl suspend";
        "${mod}+Shift+F9" = "exec rfkill toggle bluetooth";
        "Alt+F4" = "kill";
        "${mod}+Shift+c" = "reload";
        "${mod}+Tab" = "workspace next";
        "${mod}+v" = "exec copyq show";
        "${mod}+d" = "exec ${menuCommand}";
        "${mod}+l" = "exec hyprlock";
        "${mod}+Shift+s" = "exec ${screenshotClip}";
        "${caps}+Shift+s" = "exec ${screenshotSave}";
        "${mod}+p" = "exec curl -s ipinfo.io/ip | wl-copy";
        "${mod}+Return" = "exec foot";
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
        "XF86AudioRaiseVolume" = "exec wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.05+";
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
      // lib.optionalAttrs (!isMac) (
        {
          "${mod}+space" = "focus mode_toggle";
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
      )
      // lib.optionalAttrs isMac (
        {
          # Keep Mod4+Space free for XKB US/RU layout toggle (grp:win_space_toggle).
          "${mod}+m" = "focus mode_toggle";
          # Display & keyboard backlight
          "XF86MonBrightnessUp" = "exec brightnessctl -c backlight s +10%";
          "XF86MonBrightnessDown" = "exec brightnessctl -c backlight s 10%-";
          "XF86KbdBrightnessUp" = kbdBrightnessUp;
          "XF86KbdBrightnessDown" = kbdBrightnessDown;
          "Shift+XF86MonBrightnessUp" = kbdBrightnessUp;
          "Shift+XF86MonBrightnessDown" = kbdBrightnessDown;
          # Power button is remapped to KEY_DELETE in mac/default.nix; ignore raw XF86PowerOff in live sessions.
          "XF86PowerOff" = "nop";
        }
        # MacBook keyboard has no dedicated Home/End/PgUp/PgDn/Ins/Del cluster:
        # Mod4+1..9,0 for workspaces 1-10, Caps(Hyper)+q/w/e/r/t/y for workspaces 7-12.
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
      );

      modes.resize = {
        Left = "resize shrink width 10px";
        Down = "resize grow height 10px";
        Up = "resize shrink height 10px";
        Right = "resize grow width 10px";
        Return = "mode default";
        Escape = "mode default";
      };
    };
    extraConfig = ''
      bindgesture {
        swipe:4:left exec ${screenshotClip}
        swipe:4:right exec ${screenshotSave}
        swipe:4:up exec ${gracefulPower "reboot"}
        swipe:4:down exec ${gracefulPower "poweroff"}
      }
      # Catch Edge's empty tooltip windows: float them, remove borders, snap to mouse, and prevent focus
      for_window [app_id="^$" title="^$"] floating enable, border none
      no_focus [app_id="^$" title="^$"]
    '';
  };
}
