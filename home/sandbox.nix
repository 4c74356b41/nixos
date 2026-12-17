{
  config,
  lib,
  pkgs,
  isMac ? false,
  ...
}:
let
  bwrap = lib.getExe pkgs.bubblewrap;
  mkdir = "${pkgs.coreutils}/bin/mkdir";
  idBin = "${pkgs.coreutils}/bin/id";

  mkBwrapApp =
    {
      name,
      pkg,
      binName ? name,
      extraArgs ? [ ],
      extraEnv ? { },
      shareNet ? true,
      allowDownloads ? true,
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
        ${lib.optionalString allowDownloads ''${mkdir} -p "${config.home.homeDirectory}/downloads"''}

        wayland_sock="$rt/''${WAYLAND_DISPLAY:-wayland-1}"
        pw_sock="$rt/pipewire-0"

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
          --ro-bind /sys/dev/char /sys/dev/char
          --ro-bind /sys/devices /sys/devices
          --tmpfs /tmp
          --tmpfs /run
          --ro-bind-try /run/opengl-driver /run/opengl-driver
          --dir "$rt"
          --chmod 0700 "$rt"
          --bind "$state_home" "${config.home.homeDirectory}"
          ${lib.optionalString allowDownloads ''--bind "${config.home.homeDirectory}/downloads" "${config.home.homeDirectory}/downloads"''}
          --setenv HOME "${config.home.homeDirectory}"
          --setenv XDG_RUNTIME_DIR "$rt"
          --unsetenv DBUS_SESSION_BUS_ADDRESS
          --unsetenv DBUS_SYSTEM_BUS_ADDRESS
          ${envArgs}
        )

        [ -S "$wayland_sock" ] && bwrap_args+=(--bind "$wayland_sock" "$wayland_sock")
        [ -S "$pw_sock" ] && bwrap_args+=(--ro-bind "$pw_sock" "$pw_sock")

        exec ${bwrap} "''${bwrap_args[@]}" -- ${realBin} ${argStr} "$@"
      '';
    in
    lib.hiPrio (
      pkgs.symlinkJoin {
        name = "${name}-bwrap";
        paths = [
          wrapper
          pkg
        ];
        postBuild = ''
          rm -f "$out/bin/${binName}"
          cp -L "${wrapper}/bin/${binName}" "$out/bin/${binName}"
          chmod +x "$out/bin/${binName}"
        '';
      }
    );
in
lib.mkIf isMac {
  home.packages = [
    pkgs.bubblewrap
    (mkBwrapApp {
      name = "telegram";
      pkg = pkgs.telegram-desktop;
      binName = "Telegram";
      extraEnv = {
        # Avoid WebKitGTK DMABUF black screen in Mini Apps embedded via
        # Telegram's in-process QWaylandCompositor.
        WEBKIT_DISABLE_DMABUF_RENDERER = "1";
      };
    })
    (mkBwrapApp {
      name = "zapzap";
      pkg = pkgs.zapzap;
      extraEnv = {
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
      extraArgs = [
        "--ozone-platform=wayland"
        "--enable-features=WaylandWindowDecorations"
      ];
    })
    (mkBwrapApp {
      name = "ksnip";
      pkg = pkgs.ksnip;
      shareNet = false;
    })
  ];
}
