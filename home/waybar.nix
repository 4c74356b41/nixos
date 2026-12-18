{
  isMac,
  lib,
  pkgs,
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

      #language,
      #clock,
      #bluetooth,
      #battery,
      #network {
        margin: 6px 3px;
        padding: 6px 12px;
        color: #181825;
      }

      #language.us {
        background-color: #f9e2af;
      }

      #language.ru {
        background-color: #fab387;
      }

      #clock {
        background-color: #cba6f7;
      }

      #bluetooth {
        background-color: #89b4fa;
      }

      #bluetooth.connected {
        background-color: #74c7ec;
      }

      #bluetooth.discoverable {
        background-color: #f9e2af;
      }

      #battery {
        background-color: #b9f27c;
      }

      #battery.warning {
        background-color: #f9e2af;
      }

      #battery.critical {
        background-color: #f38ba8;
      }

      #network {
        background-color: #94e2d5;
      }

      #bluetooth.disabled,
      #bluetooth.off,
      #network.disconnected,
      #network.disabled {
        background-color: #6c7086;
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

    settings.mainBar = {
      layer = "top";
      position = "top";
      # One monitor only: the built-in screen on mac, the code/browser
      # monitor (workspaces 7-12, see home/sway.nix) on the desktop.
      output =
        if isMac then
          [
            "eDP-1"
            "Unknown-1"
          ]
        else
          "HDMI-A-1";

      ${if isMac then "modules-left" else "modules-center"} = [
        "sway/language"
        "clock"
        "network"
        "bluetooth"
      ]
      ++ lib.optional isMac "battery";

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
        # Waybar 0.15 clears both IPv4 and IPv6 caches on any global RTM_DELADDR
        # (e.g. IPv6 privacy rotation or DHCPv6 DAD failure), dropping into "linked"
        # even while IPv4 and the default route are up. Offline states still hit
        # "disconnected" / "disabled".
        format-linked = "wifi";
        format-disconnected = "off";
        format-disabled = "off";
        tooltip = false;

        on-click = lib.getExe' pkgs.networkmanager_dmenu "networkmanager_dmenu";
        on-click-right = lib.getExe' pkgs.networkmanagerapplet "nm-connection-editor";
      }
      // lib.optionalAttrs isMac {
        # apple_centauri's nl80211 state causes Waybar to fall through from
        # format-wifi to format-ethernet/format ({ifname} = wlp1s0f0).
        format-ethernet = "wifi";
        format = "wifi";
      };

      bluetooth = {
        format-off = "bt";
        format-on = "bt";
        format = "bt"; # only needed so that there is no UI bug during BT device transition
        format-connected-battery = "{device_battery_percentage}%";
        tooltip = false;

        on-click = lib.getExe' pkgs.rofi-bluetooth "rofi-bluetooth";
        on-click-right = "exec rfkill toggle bluetooth";
      };
    }
    // lib.optionalAttrs isMac {
      battery = {
        bat = "macsmc-battery";
        adapter = "macsmc-ac";
        interval = 30;
        format-charging = "▲▲ {capacity}%";
        format-discharging = "{capacity}% ▼▼";
        states = {
          warning = 30;
          critical = 13;
        };
      };
    };
  };
}
