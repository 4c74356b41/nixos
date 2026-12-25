{
  config,
  isMac,
  lib,
  pkgs,
  ...
}:
let
  eww = lib.getExe pkgs.eww;
  swaymsg = lib.getExe' pkgs.sway "swaymsg";
  jq = lib.getExe pkgs.jq;
  ip = lib.getExe' pkgs.iproute2 "ip";
  grep = lib.getExe pkgs.gnugrep;
  awk = lib.getExe pkgs.gawk;
  sed = lib.getExe pkgs.gnused;
  head = lib.getExe' pkgs.coreutils "head";
  date = lib.getExe' pkgs.coreutils "date";
  sleep = lib.getExe' pkgs.coreutils "sleep";
  bluetoothctl = lib.getExe' pkgs.bluez "bluetoothctl";
  dbusMonitor = lib.getExe' pkgs.dbus "dbus-monitor";
  rfkill = lib.getExe' pkgs.util-linux "rfkill";
  foot = lib.getExe pkgs.foot;
  wifitui = lib.getExe pkgs.wifitui;
  nmcli = lib.getExe' pkgs.networkmanager "nmcli";
  bluetui = lib.getExe pkgs.bluetui;

  aocDesc = "AOC Q32V5CE VSANCJA000111";

  langScript = pkgs.writeShellScript "hud-lang" ''
    set -eu
    emit() {
      case "$1" in
        *Russian*) printf '{"text":"ru","cls":"ru"}\n' ;;
        *)         printf '{"text":"us","cls":"us"}\n' ;;
      esac
    }
    cur="$(${swaymsg} -t get_inputs 2>/dev/null | ${jq} -r '[.[] | select(.type == "keyboard" and .xkb_active_layout_name != null)][0].xkb_active_layout_name // ""' || true)"
    emit "$cur"
    ${swaymsg} -t subscribe -m '["input"]' \
      | ${jq} --unbuffered -r 'select(.change == "xkb_layout") | .input.xkb_active_layout_name // empty' \
      | while IFS= read -r layout; do
          emit "$layout"
        done
  '';

  wifiToggleScript = pkgs.writeShellScript "hud-wifi-toggle" ''
    set -eu
    if ${nmcli} radio wifi | ${grep} -qx enabled; then
      ${nmcli} radio wifi off
    else
      ${nmcli} radio wifi on
    fi
  '';

  netScript = pkgs.writeShellScript "hud-net" ''
    set -eu
    if ${ip} -4 -o addr show up scope global 2>/dev/null | ${grep} -q .; then
      printf '{"text":"wifi","cls":"on"}\n'
    else
      printf '{"text":"off","cls":"off"}\n'
    fi
  '';

  btScript = pkgs.writeShellScript "hud-bt" ''
    set -eu
    emit() {
      if ! ${bluetoothctl} show 2>/dev/null | ${grep} -q 'Powered: yes'; then
        printf '{"text":"bt","cls":"off"}\n'
        return
      fi
      devs="$(${bluetoothctl} devices Connected 2>/dev/null || true)"
      if [ -z "$devs" ]; then
        printf '{"text":"bt","cls":"on"}\n'
        return
      fi
      bat=""
      while IFS= read -r line; do
        mac="$(printf '%s\n' "$line" | ${awk} '{print $2}')"
        [ -n "$mac" ] || continue
        pct="$(${bluetoothctl} info "$mac" 2>/dev/null | ${sed} -n 's/.*Battery Percentage:.*(\([0-9]\+\)).*/\1/p' | ${head} -n1 || true)"
        if [ -n "$pct" ]; then
          bat="''${pct}%"
          break
        fi
      done <<< "$devs"
      printf '{"text":"%s","cls":"connected"}\n' "''${bat:-bt}"
    }
    emit
    ${dbusMonitor} --system \
      "type='signal',sender='org.bluez',interface='org.freedesktop.DBus.Properties',member='PropertiesChanged'" \
      2>/dev/null \
      | ${grep} --line-buffered -E 'string "(Powered|Connected|Percentage)"' \
      | while IFS= read -r _; do
          emit
        done
  '';

  clockScript = pkgs.writeShellScript "hud-clock" ''
    set -eu
    d="$(${date} '+%a/%d.%m@%H:%M')"
    printf '%s\n' "''${d,,}"
  '';

  batScript = pkgs.writeShellScript "hud-bat" ''
    set -eu
    bat="/sys/class/power_supply/macsmc-battery"
    if [ ! -r "$bat/capacity" ]; then
      printf '{"text":"","cls":"normal"}\n'
      exit 0
    fi
    cap="$(<"$bat/capacity")"
    status="$(<"$bat/status")"
    cls="normal"
    case "$status" in
      Charging)
        cls="charging"
        text="▲▲ ''${cap}%"
        ;;
      Discharging)
        if [ "$cap" -le 13 ]; then
          cls="critical"
        elif [ "$cap" -le 30 ]; then
          cls="warning"
        fi
        text="''${cap}% ▼▼"
        ;;
      *)
        text="''${cap}%"
        ;;
    esac
    printf '{"text":"%s","cls":"%s"}\n' "$text" "$cls"
  '';

  hudRunScript = pkgs.writeShellScript "eww-hud-run" ''
    set -eu
    ${eww} daemon --no-daemonize &
    daemon_pid=$!
    watch_pid=""
    cleanup() {
      [ -n "$watch_pid" ] && kill "$watch_pid" 2>/dev/null || true
      kill "$daemon_pid" 2>/dev/null || true
    }
    trap cleanup EXIT TERM INT

    for ((i = 0; i < 50; i++)); do
      ${eww} ping >/dev/null 2>&1 && break
      ${sleep} 0.1
    done

    ${lib.optionalString (!isMac) ''
      current_screen=""
      pick_screen() {
        local outputs
        outputs="$(${swaymsg} -t get_outputs 2>/dev/null || true)"
        [ -n "$outputs" ] || return 0
        ${jq} -r --arg aoc ${lib.escapeShellArg aocDesc} '
          [ .[] | select(.active) ] as $act
          | first(
              ($act[] | select(((.make // "") + " " + (.model // "") + " " + (.serial // "")) == $aoc) | .name),
              ($act[] | select(.name == "HDMI-A-1") | .name),
              ($act[0].name // empty)
            ) // empty
        ' <<<"$outputs"
      }
    ''}

    open_hud() {
      ${
        if isMac then
          ''
            ${eww} active-windows 2>/dev/null | ${grep} -q '^hud:' \
              || ${eww} open hud >/dev/null 2>&1 \
              || true
          ''
        else
          ''
            local target
            target="$(pick_screen || true)"
            [ -n "$target" ] || return 0
            if [ "$target" != "$current_screen" ] || ! ${eww} active-windows 2>/dev/null | ${grep} -q '^hud:'; then
              ${eww} close hud >/dev/null 2>&1 || true
              if ${eww} open hud --screen "$target" >/dev/null 2>&1; then
                current_screen="$target"
              fi
            fi
          ''
      }
    }
    open_hud

    ${swaymsg} -t subscribe -m '["output"]' | while IFS= read -r _; do
      ${sleep} 0.2
      open_hud
    done &
    watch_pid=$!

    wait "$daemon_pid"
  '';
in
{
  home.packages = [ pkgs.eww ];

  xdg.configFile = {
    "eww/eww.yuck" = {
      force = true;
      text = ''
        (deflisten lang :initial '{"text":"us","cls":"us"}'
          "${langScript}")

        (defpoll clock :interval "5s"
          "${clockScript}")

        (defpoll net :interval "5s" :initial '{"text":"off","cls":"off"}'
          "${netScript}")

        (deflisten bt :initial '{"text":"bt","cls":"off"}'
          "${btScript}")
        ${lib.optionalString isMac ''

          (defpoll bat :interval "60s" :initial '{"text":"","cls":"normal"}'
            "${batScript}")
        ''}

        (defwindow hud
          ${lib.optionalString isMac '':monitor "eDP-1"''}
          :geometry (geometry :x "${if isMac then "849px" else "4px"}"
                              :y "1px"
                              :anchor "top right")
          :stacking "overlay"
          :exclusive false
          :focusable false
          (box :class "hud" :space-evenly false :spacing 6
            (label :class "chip lang-''${lang.cls}" :text "''${lang.text}")
            (label :class "chip clock" :text clock)
            (eventbox :class "clickable"
                      :onclick "${foot} --app-id=wifitui -T wifitui ${wifitui} >/dev/null 2>&1 &"
                      :onrightclick "${wifiToggleScript} >/dev/null 2>&1 &"
              (label :class "chip net-''${net.cls}" :text "''${net.text}"))
            (eventbox :class "clickable"
                      :onclick "${foot} --app-id=bluetui -T bluetui ${bluetui} >/dev/null 2>&1 &"
                      :onrightclick "${rfkill} toggle bluetooth >/dev/null 2>&1 &"
              (label :class "chip bt-''${bt.cls}" :text "''${bt.text}"))
            ${lib.optionalString isMac ''(label :class "chip bat-''${bat.cls}" :text "''${bat.text}")''}))
      '';
    };

    "eww/eww.scss" = {
      force = true;
      text = ''
        * {
          all: unset;
          font-family: "JetBrainsMono Nerd Font";
          font-size: 11px;
          font-weight: 500;
        }

        window {
          background-color: transparent;
        }

        .hud {
          background-color: rgba(24, 24, 37, 0.88);
          border: 1px solid rgba(205, 214, 244, 0.12);
          border-radius: 6px;
          padding: 0px 6px;
        }

        .chip {
          padding: 0px 4px 2px 4px;
          border-radius: 4px;
        }

        .clickable:hover .chip {
          background-color: rgba(205, 214, 244, 0.12);
        }

        .lang-us { color: #a6adc8; }
        .lang-ru { color: #fab387; }

        .clock { color: #cdd6f4; }

        .net-on  {
          color: #a6e3a1;
          background-color: rgba(166, 227, 161, 0.18);
          font-weight: 700;
        }
        .net-off { color: #f38ba8; }

        .bt-on        { color: #a6adc8; }
        .bt-connected {
          color: #89b4fa;
          background-color: rgba(137, 180, 250, 0.20);
          font-weight: 700;
        }
        .bt-off       { color: #585b70; }

        .bat-normal   { color: #a6adc8; }
        .bat-charging { color: #a6e3a1; }
        .bat-warning  { color: #f9e2af; }
        .bat-critical { color: #f38ba8; }
      '';
    };
  };

  systemd.user.services.eww = {
    Unit = {
      Description = "Eww floating status HUD";
      PartOf = [ "sway-session.target" ];
      After = [ "sway-session.target" ];
      X-Restart-Triggers = [
        config.xdg.configFile."eww/eww.yuck".source
        config.xdg.configFile."eww/eww.scss".source
      ];
    };
    Service = {
      ExecStart = "${hudRunScript}";
      Restart = "on-failure";
      RestartSec = 2;
    };
    Install.WantedBy = [ "sway-session.target" ];
  };
}
