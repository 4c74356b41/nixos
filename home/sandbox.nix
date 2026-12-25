{
  config,
  isMac,
  lib,
  pkgs,
  ...
}:
let
  bwrap = lib.getExe pkgs.bubblewrap;
  mkdir = lib.getExe' pkgs.coreutils "mkdir";
  idBin = lib.getExe' pkgs.coreutils "id";

  mkBwrapApp =
    {
      name,
      pkg,
      binName ? name,
      extraArgs ? [ ],
      extraEnv ? { },
      shareNet ? true,
      allowDownloads ? true,
      downloadsDir ? "${config.home.homeDirectory}/downloads",
      downloadsTarget ? downloadsDir,
      maskPaths ? [ ],
      allowVideoAccel ? false,
    }:
    let
      realBin = "${pkg}/bin/${binName}";
      envArgs = lib.concatStringsSep " " (
        lib.mapAttrsToList (k: v: "--setenv ${k} ${lib.escapeShellArg v}") extraEnv
      );
      argStr = lib.concatMapStringsSep " " lib.escapeShellArg extraArgs;
      wrapper = pkgs.writeShellScriptBin binName ''
        set -eu
        uid="$(${idBin} -u)"
        rt="''${XDG_RUNTIME_DIR:-/run/user/$uid}"
        state_home="${config.home.homeDirectory}/.local/state/sandbox/${name}"
        ${mkdir} -p "$state_home"
        ${lib.optionalString allowDownloads ''${mkdir} -p ${lib.escapeShellArg downloadsDir}''}

        wayland_sock="$rt/''${WAYLAND_DISPLAY:-wayland-1}"
        pw_sock="$rt/pipewire-0"
        pulse_dir="$rt/pulse"

        bwrap_args=(
          --unshare-all
          ${lib.optionalString shareNet "--share-net"}
          --die-with-parent
          --new-session
          --ro-bind /nix/store /nix/store
          --ro-bind /etc /etc
          --proc /proc
          --dev /dev
          --dev-bind /dev/dri /dev/dri
          --ro-bind-try /sys/class/drm /sys/class/drm
          --ro-bind /sys/dev/char /sys/dev/char
          --ro-bind /sys/devices /sys/devices
          --tmpfs /tmp
          --tmpfs /run
          --ro-bind-try /run/opengl-driver /run/opengl-driver
          ${lib.optionalString shareNet "--ro-bind-try /run/systemd/resolve /run/systemd/resolve"}
          --dir "$rt"
          --chmod 0700 "$rt"
          --bind "$state_home" "${config.home.homeDirectory}"
          ${lib.optionalString allowDownloads ''--bind ${lib.escapeShellArg downloadsDir} ${lib.escapeShellArg downloadsTarget}''}
          --setenv HOME "${config.home.homeDirectory}"
          --setenv XDG_RUNTIME_DIR "$rt"
          --unsetenv DBUS_SESSION_BUS_ADDRESS
          --unsetenv DBUS_SYSTEM_BUS_ADDRESS
          ${envArgs}
        )

        [ -S "$wayland_sock" ] && bwrap_args+=(--bind "$wayland_sock" "$wayland_sock")
        [ -S "$pw_sock" ] && bwrap_args+=(--ro-bind "$pw_sock" "$pw_sock")
        # Bind the directory (not the socket file) so recreated pulse/native inodes
        # stay visible inside the sandbox after pipewire-pulse.socket restarts.
        # Set PULSE_SERVER explicitly so libpulse connects directly without running
        # pa_make_secure_dir() on the read-only 0755 pulse directory (EROFS).
        [ -d "$pulse_dir" ] && bwrap_args+=(
          --ro-bind "$pulse_dir" "$pulse_dir"
          --setenv PULSE_SERVER "unix:$pulse_dir/native"
        )
        ${lib.concatMapStringsSep "\n        " (
          p: ''[ -d ${lib.escapeShellArg p} ] && bwrap_args+=(--tmpfs ${lib.escapeShellArg p})''
        ) maskPaths}
        ${lib.optionalString allowVideoAccel ''
          for v in /sys/class/video4linux/video*; do
            [ -r "$v/name" ] && [ "$(<"$v/name")" = "avd" ] || continue
            dev="/dev/''${v##*/}"
            [ -c "$dev" ] && bwrap_args+=(--dev-bind "$dev" "$dev")
          done
          for m in /sys/bus/media/devices/media*; do
            [ -r "$m/model" ] && [ "$(<"$m/model")" = "avd" ] || continue
            dev="/dev/''${m##*/}"
            [ -c "$dev" ] && bwrap_args+=(--dev-bind "$dev" "$dev")
          done
        ''}

        exec ${bwrap} "''${bwrap_args[@]}" -- ${realBin} ${argStr} "$@"
      '';
    in
    pkgs.symlinkJoin {
      name = "${name}-bwrap";
      paths = [ pkg ];
      postBuild = ''
        mkdir -p "$out/bin"
        rm -f "$out/bin/${binName}"
        ln -s "${wrapper}/bin/${binName}" "$out/bin/${binName}"
        if [ -d "${pkg}/share/applications" ]; then
          if [ -L "$out/share" ]; then
            rm "$out/share"
            mkdir -p "$out/share"
            for d in "${pkg}/share/"*; do
              [ "$(basename "$d")" = "applications" ] && continue
              ln -s "$d" "$out/share/$(basename "$d")"
            done
          else
            rm -rf "$out/share/applications"
          fi
          mkdir -p "$out/share/applications"
          for f in "${pkg}/share/applications/"*.desktop; do
            [ -e "$f" ] || continue
            sed -e "s|${pkg}/bin/${binName}|$out/bin/${binName}|g" \
                -e "s|^DBusActivatable=true$|DBusActivatable=false|" \
                "$f" > "$out/share/applications/$(basename "$f")"
          done
        fi
      '';
    };
in
{
  home.packages = [
    pkgs.bubblewrap
    (mkBwrapApp {
      name = "ksnip";
      pkg = pkgs.ksnip;
      shareNet = false;
    })
    (mkBwrapApp {
      name = "telegram";
      pkg = pkgs.telegram-desktop;
      binName = "Telegram";
      downloadsDir = "${config.home.homeDirectory}/downloads/tg";
      downloadsTarget = "${config.home.homeDirectory}/Downloads";
    })
    (mkBwrapApp {
      name = "zapzap";
      pkg = pkgs.zapzap;
      downloadsDir = "${config.home.homeDirectory}/downloads/zz";
      downloadsTarget = "${config.home.homeDirectory}/Downloads";
      extraEnv = lib.optionalAttrs isMac {
        # Workaround for Aurora G18 GPU EIO fault in QtWebEngine: Chromium
        # disables GPU compositing, and Qt Quick's RHI scene graph (used by
        # QWebEngineView) also needs the software backend so MainWindow commits
        # its Wayland surface instead of running invisible in the background.
        QTWEBENGINE_CHROMIUM_FLAGS = "--disable-gpu --disable-gpu-compositing";
        QT_QUICK_BACKEND = "software";
      };
    })
    (mkBwrapApp {
      name = "chromium";
      pkg = pkgs.chromium;
      allowVideoAccel = isMac;
      # helium-flake writes policies to both /etc/helium/policies and
      # /etc/chromium/policies; mask the latter so Chromium stays clean.
      maskPaths = [ "/etc/chromium/policies" ];
      extraArgs = [
        "--ozone-platform=wayland"
        "--enable-features=VaapiVideoDecodeLinuxGL,VaapiVideoDecoder,WaylandWindowDecorations"
      ];
    })
  ];
}
