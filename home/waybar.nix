{
  lib,
  pkgs,
  isLaptop,
  isMac ? false,
  ...
}:

{
  programs.waybar = {
    enable = true;
    systemd.enable = true;

    style = ''
      * {
        border: none;
        border-radius: 0;
        min-height: 0;
        font-family: JetBrainsMono Nerd Font;
        font-size: 13px;
      }

      window#waybar {
        background-color: #181825;
        transition-property: background-color;
        transition-duration: 0.5s;
      }

      window#waybar.hidden {
        opacity: 0.5;
      }

      #language {
        border-radius: 0;
        margin: 6px 3px;
        padding: 6px 12px;
        color: #181825;
        font-family: JetBrainsMono Nerd Font;
        font-size: 13px;
      }

      #language.us {
        background-color: #f9e2af;
      }

      #language.ru {
        background-color: #fab387;
      }

      #workspaces button {
        all: initial;
        min-width: 0;
        box-shadow: inset 0 -3px transparent;
        padding: 6px 18px;
        margin: 6px 3px;
        border-radius: 0;
        background-color: #1e1e2e;
        color: #cdd6f4;
      }

      #workspaces button.active {
        color: #1e1e2e;
        background-color: #cdd6f4;
      }

      #workspaces button:hover {
        box-shadow: inherit;
        text-shadow: inherit;
        color: #1e1e2e;
        background-color: #cdd6f4;
      }

      #workspaces button.urgent {
        background-color: #f38ba8;
      }

      #clock {
        border-radius: 0;
        margin: 6px 3px;
        padding: 6px 12px;
        color: #181825;
        font-family: JetBrainsMono Nerd Font;
        background-color: #cba6f7;
      }

      #bluetooth {
        border-radius: 0;
        margin: 6px 3px;
        padding: 6px 12px;
        color: #181825;
        background-color: #89b4fa;
      }

      #bluetooth.disabled {
        background-color: #6c7086;
      }

      #bluetooth.off {
        background-color: #6c7086;
      }

      #bluetooth.on {
        background-color: #89b4fa;
      }

      #bluetooth.connected {
        background-color: #74c7ec;
      }

      #bluetooth.discoverable {
        background-color: #f9e2af;
      }

      #battery {
        border-radius: 0;
        margin: 6px 3px;
        padding: 6px 12px;
        color: #181825;
        background-color: #b9f27c;
      }
      #battery.warning {
        background-color: #f9e2af;
      }
      #battery.critical {
        background-color: #f38ba8;
      }

      /* Tooltip styling */
      tooltip {
        border-radius: 8px;
        padding: 15px;
        background-color: #131822;
      }

      tooltip label {
        padding: 5px;
        background-color: #131822;
      }

      #network {
        border-radius: 0;
        margin: 6px 3px;
        padding: 6px 12px;
        color: #181825;
        background-color: #94e2d5;
      }

      #network.disconnected {
        background-color: #6c7086;
      }

      #network.disabled {
        background-color: #6c7086;
      }

      #network.linked {
        background-color: #6c7086;
      }

      #network.wifi {
        background-color: #94e2d5;
      }

      tooltip {
        border-radius: 8px;
        padding: 15px;
        background-color: #131822;
      }

      tooltip label {
        padding: 5px;
        background-color: #131822;
      }
    '';

    settings = {
      mainBar = {
        layer = "top";
        position = "top";
        # One monitor only: the built-in screen on laptops, the code/browser
        # monitor (workspaces 7-12, see home/sway.nix) on the desktop.
        output =
          if isMac then
            [
              "eDP-1"
              "Unknown-1"
            ]
          else if isLaptop then
            "eDP-1"
          else
            "HDMI-A-1";

        ${if isLaptop then "modules-left" else "modules-center"} = [
          "sway/language"
          "clock"
          "network"
          "bluetooth"
        ]
        ++ (lib.optional isLaptop "battery");

        "sway/language" = {
          format = "{}";
          format-us = "US";
          format-ru = "RU";
          tooltip = false;
        };

        clock = {
          format = "[{:%a] %H:%M [%d %b}]";
          tooltip = false;
        };

        network = {
          interval = 5;
          family = "ipv4";

          format-wifi = "wifi";
          format-disconnected = "off";
          format-disabled = "off";
          tooltip = false;

          on-click = "${pkgs.networkmanager_dmenu}/bin/networkmanager_dmenu";
          on-click-right = "${pkgs.networkmanagerapplet}/bin/nm-connection-editor";
        }
        // lib.optionalAttrs isMac {
          # apple_centauri's nl80211 state causes Waybar to fall through from
          # format-wifi to format-ethernet/format ({ifname} = wlp1s0f0).
          format-ethernet = "wifi";
          format-linked = "off";
          format = "wifi";
        };

        bluetooth = {
          format-off = "bt";
          format-on = "bt";
          format = "bt"; # only needed so that there is no UI bug during BT device transition
          format-connected-battery = "{device_battery_percentage}%";
          tooltip = false;

          on-click = "${pkgs.rofi-bluetooth}/bin/rofi-bluetooth";
          on-click-right = "exec rfkill toggle bluetooth";
        };
      }
      // (lib.optionalAttrs isLaptop {
        battery = {
          interval = 30;
          format-charging = "▲▲ {capacity}%";
          format-discharging = "{capacity}% ▼▼";
          states = {
            warning = 30;
            critical = 13;
          };
        };
      });
    };
  };
}
