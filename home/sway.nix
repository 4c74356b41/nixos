{
  lib,
  pkgs,
  isLaptop,
  isMac ? false,
  ...
}:
let
  mkWorkspaceOutputList =
    output: workspaces:
    map (ws: {
      workspace = toString ws;
      inherit output;
    }) workspaces;
  mkWorkspaceOutputs = outputs: lib.flatten (lib.mapAttrsToList mkWorkspaceOutputList outputs);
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
        {
          monitor = "";
          text = "$TIME";
          color = "rgb(0, 0, 0)";
          font_size = 64;
          font_family = "JetBrainsMono Nerd Font";
          position = "0, 120";
          halign = "center";
          valign = "center";
        }
        {
          monitor = "";
          text = ''cmd[update:60000] date +"%Y-%m-%d"'';
          color = "rgb(0, 0, 0)";
          font_size = 20;
          font_family = "JetBrainsMono Nerd Font";
          position = "0, 55";
          halign = "center";
          valign = "center";
        }
        {
          monitor = "";
          text = "$LAYOUT";
          color = "rgb(0, 0, 0)";
          font_size = 16;
          font_family = "JetBrainsMono Nerd Font";
          position = "0, -125";
          halign = "center";
          valign = "center";
        }
      ]
      ++ lib.optional isMac {
        monitor = "";
        text = "$FPRINTPROMPT";
        color = "rgb(0, 0, 0)";
        font_size = 14;
        font_family = "JetBrainsMono Nerd Font";
        position = "0, -155";
        halign = "center";
        valign = "center";
      };
    };
  };

  wayland.windowManager.sway = {
    enable = true;
    package = null;
    config = {
      modifier = "Mod4";
      terminal = "foot";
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

      menu = "rofi -show combi -combi-modes drun,run -modes combi";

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
          else if isLaptop then
            {
              "eDP-1" = {
                mode = "1920x1080@60.056Hz";
                position = "760,1440";
              };
              "DP-1" = {
                mode = "3440x1440@99.982Hz";
                position = "0,0";
              };
            }
          else
            # Old single ultrawide setup:
            # {
            #   "HDMI-A-1" = {
            #     mode = "3440x1440@99.982Hz";
            #     position = "0,0";
            #   };
            # }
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
        ++ lib.optionals isMac [
          "Telegram"
          "zapzap"
          "chromium"
        ]
        ++ lib.optionals (!isMac) [
          "flatpak run org.telegram.desktop"
          "flatpak run com.rtosta.zapzap"
          "flatpak run org.mozilla.thunderbird_esr"
          "exec flatpak run --socket=wayland --socket=pulseaudio com.microsoft.Edge --ozone-platform-hint=wayland --enable-features=VaapiVideoDecodeLinuxGL,VaapiVideoDecoder,WaylandWindowDecorations --ignore-gpu-blocklist --enable-gpu-rasterization --enable-zero-copy"
        ]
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
          (mkWorkspaceOutputList [
            "eDP-1"
            "DP-1"
            "DP-2"
            "HDMI-A-1"
          ] (lib.range 1 6))
          ++ (mkWorkspaceOutputList [
            "DP-1"
            "DP-2"
            "HDMI-A-1"
            "eDP-1"
          ] (lib.range 7 12))
        else if isLaptop then
          mkWorkspaceOutputs {
            "eDP-1" = lib.range 1 6; # Win + Home/PgUp/End/PgDn/Ins/Del
            "DP-1" = lib.range 7 12; # Caps + Home/PgUp/End/PgDn/Ins/Del
          }
        else
          mkWorkspaceOutputs {
            "DP-7" = lib.range 1 6; # Win + Home/PgUp/End/PgDn/Ins/Del (Right)
            "HDMI-A-1" = lib.range 7 12; # Caps + Home/PgUp/End/PgDn/Ins/Del (Left)
          };

      assigns = {
        # First monitor (Win + nav, workspaces 1-6):
        "1" = [ { app_id = "foot"; } ];
        "2" = [
          { app_id = "org.telegram.desktop"; }
          { app_id = "com.rtosta.zapzap"; }
          { app_id = "zapzap"; }
        ];
        "3" = [
          { app_id = "org.keepassxc.KeePassXC"; }
          { app_id = "org.mozilla.thunderbird_esr"; }
          { app_id = "aerc"; }
        ];
        "4" = [ { app_id = "org.ksnip.ksnip"; } ];

        # Second monitor (Caps + nav, workspaces 7-12):
        "7" = [ { app_id = "code"; } ];
        "8" = [ { app_id = "helium"; } ];
        "9" = [
          { app_id = "microsoft-edge"; }
          { app_id = "chromium-browser"; }
          { app_id = "chromium"; }
        ];
        "10" = [ { app_id = "org.gnome.Boxes"; } ];
      };

      floating = {
        criteria = [
          { app_id = "com.github.hluk.copyq"; }
        ];
      };

      bindkeysToCode = true;
      keybindings =
        let
          mod = "Mod4";
          caps = "Mod3";
          menuCommand = "rofi -show combi -combi-modes drun,run -modes combi";
        in
        {
          "${mod}+Shift+F12" =
            "exec sh -c 'swaymsg \"[app_id=.*] kill; [class=.*] kill\"; sleep 1.5; systemctl poweroff'";
          "${mod}+Shift+F11" =
            "exec sh -c 'swaymsg \"[app_id=.*] kill; [class=.*] kill\"; sleep 1.5; systemctl reboot'";
          "${mod}+Shift+F10" = "exec systemctl suspend";
          "${mod}+Shift+F9" = "exec rfkill toggle bluetooth";
          "Alt+F4" = "kill";
          "${mod}+Shift+c" = "reload";
          "${mod}+Tab" = "workspace next";
          "${mod}+v" = "exec copyq show";
          "${mod}+d" = "exec ${menuCommand}";
          "${mod}+l" = "exec hyprlock";
          "${mod}+Shift+s" = "exec grim -g \"$(slurp)\" - | wl-copy";
          "${caps}+Shift+s" = "exec grim -g \"$(slurp)\" ~/downloads/ss-$(date +%s).png";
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
          # Win (Mod4) + nav: first monitor, workspaces 1-6
          "${mod}+Prior" = "workspace number 1";
          "${mod}+Next" = "workspace number 2";
          "${mod}+Home" = "workspace number 3";
          "${mod}+End" = "workspace number 4";
          "${mod}+Insert" = "workspace number 5";
          "${mod}+Delete" = "workspace number 6";
          "${mod}+Shift+Prior" = "move container to workspace number 1";
          "${mod}+Shift+Next" = "move container to workspace number 2";
          "${mod}+Shift+Home" = "move container to workspace number 3";
          "${mod}+Shift+End" = "move container to workspace number 4";
          "${mod}+Shift+Insert" = "move container to workspace number 5";
          "${mod}+Shift+Delete" = "move container to workspace number 6";
          # Caps (Hyper/Mod3) + nav: second monitor, workspaces 7-12
          "${caps}+Prior" = "workspace number 7";
          "${caps}+Next" = "workspace number 8";
          "${caps}+Home" = "workspace number 9";
          "${caps}+End" = "workspace number 10";
          "${caps}+Insert" = "workspace number 11";
          "${caps}+Delete" = "workspace number 12";
          "${caps}+Shift+Prior" = "move container to workspace number 7";
          "${caps}+Shift+Next" = "move container to workspace number 8";
          "${caps}+Shift+Home" = "move container to workspace number 9";
          "${caps}+Shift+End" = "move container to workspace number 10";
          "${caps}+Shift+Insert" = "move container to workspace number 11";
          "${caps}+Shift+Delete" = "move container to workspace number 12";
          # Menu (lv3 -> Mod5) + nav: same workspaces as Win/Caps, backup set
          "Mod5+Prior" = "workspace number 1";
          "Mod5+Home" = "workspace number 2";
          "Mod5+Insert" = "workspace number 3";
          "Mod5+Next" = "workspace number 7";
          "Mod5+End" = "workspace number 8";
          "Mod5+Delete" = "workspace number 9";
          "Mod5+Shift+Prior" = "move container to workspace number 1";
          "Mod5+Shift+Home" = "move container to workspace number 2";
          "Mod5+Shift+Insert" = "move container to workspace number 3";
          "Mod5+Shift+Next" = "move container to workspace number 7";
          "Mod5+Shift+End" = "move container to workspace number 8";
          "Mod5+Shift+Delete" = "move container to workspace number 9";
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
        // (lib.optionalAttrs (!isMac) {
          "${mod}+space" = "focus mode_toggle";
        })
        // (lib.optionalAttrs isMac {
          # Replace suspend shortcut with graceful shutdown on Mac.
          "${mod}+Shift+F10" =
            "exec sh -c 'swaymsg \"[app_id=.*] kill; [class=.*] kill\"; sleep 1.5; systemctl poweroff'";
          # Keep Mod4+Space free for XKB US/RU layout toggle (grp:win_space_toggle).
          "${mod}+m" = "focus mode_toggle";
          # MacBook keyboard has no dedicated Home/End/PgUp/PgDn/Ins/Del cluster:
          # Mod4+1..9,0 for workspaces 1-10, Caps(Hyper)+q/w/e/r/t/y for workspaces 7-12.
          "${mod}+1" = "workspace number 1";
          "${mod}+2" = "workspace number 2";
          "${mod}+3" = "workspace number 3";
          "${mod}+4" = "workspace number 4";
          "${mod}+5" = "workspace number 5";
          "${mod}+6" = "workspace number 6";
          "${mod}+7" = "workspace number 7";
          "${mod}+8" = "workspace number 8";
          "${mod}+9" = "workspace number 9";
          "${mod}+0" = "workspace number 10";
          "${mod}+Shift+1" = "move container to workspace number 1";
          "${mod}+Shift+2" = "move container to workspace number 2";
          "${mod}+Shift+3" = "move container to workspace number 3";
          "${mod}+Shift+4" = "move container to workspace number 4";
          "${mod}+Shift+5" = "move container to workspace number 5";
          "${mod}+Shift+6" = "move container to workspace number 6";
          "${mod}+Shift+7" = "move container to workspace number 7";
          "${mod}+Shift+8" = "move container to workspace number 8";
          "${mod}+Shift+9" = "move container to workspace number 9";
          "${mod}+Shift+0" = "move container to workspace number 10";
          "${caps}+q" = "workspace number 7";
          "${caps}+w" = "workspace number 8";
          "${caps}+e" = "workspace number 9";
          "${caps}+r" = "workspace number 10";
          "${caps}+t" = "workspace number 11";
          "${caps}+y" = "workspace number 12";
          "${caps}+Shift+q" = "move container to workspace number 7";
          "${caps}+Shift+w" = "move container to workspace number 8";
          "${caps}+Shift+e" = "move container to workspace number 9";
          "${caps}+Shift+r" = "move container to workspace number 10";
          "${caps}+Shift+t" = "move container to workspace number 11";
          "${caps}+Shift+y" = "move container to workspace number 12";
          # Keyboard backlight (Fn+Shift+F1/F2 or dedicated kbd brightness keys)
          "XF86KbdBrightnessUp" = "exec brightnessctl -d kbd_backlight s +10%";
          "XF86KbdBrightnessDown" = "exec brightnessctl -d kbd_backlight s 10%-";
          "Shift+XF86MonBrightnessUp" = "exec brightnessctl -d kbd_backlight s +10%";
          "Shift+XF86MonBrightnessDown" = "exec brightnessctl -d kbd_backlight s 10%-";
          # Power button is remapped to KEY_DELETE in mac/owner.nix; ignore raw XF86PowerOff in live sessions.
          "XF86PowerOff" = "nop";
        })
        // (lib.optionalAttrs isLaptop {
          "XF86MonBrightnessUp" = "exec brightnessctl -c backlight s +10%";
          "XF86MonBrightnessDown" = "exec brightnessctl -c backlight s 10%-";
        });

      modes = {
        resize = {
          Left = "resize shrink width 10px";
          Down = "resize grow height 10px";
          Up = "resize shrink height 10px";
          Right = "resize grow width 10px";
          Return = "mode default";
          Escape = "mode default";
        };
      };
    };
    extraConfig = ''
      bindgesture {
        swipe:4:left exec grim -g "$(slurp)" - | wl-copy
        swipe:4:right exec grim -g "$(slurp)" ~/downloads/ss-$(date +%s).png
        swipe:4:up exec sh -c 'swaymsg "[app_id=.*] kill; [class=.*] kill"; sleep 1.5; systemctl reboot'
        swipe:4:down exec sh -c 'swaymsg "[app_id=.*] kill; [class=.*] kill"; sleep 1.5; systemctl poweroff'
      }
      # Catch Edge's empty tooltip windows: float them, remove borders, snap to mouse, and prevent focus
      for_window [app_id="^$" title="^$"] floating enable, border none
      no_focus [app_id="^$" title="^$"]
    '';
  };
}
