{
  config,
  lib,
  pkgs,
  isLaptop,
  antigravity-nix,
  openclawPackage,
  # nixpkgs-unstable,
  ...
}:
let
  openclawStateDir = "${config.home.homeDirectory}/.openclaw";
  openclawConfig = pkgs.writeText "openclaw-initial.json" (
    builtins.toJSON {
      gateway = {
        mode = "local";
        bind = "loopback";
        auth.mode = "token";
      };
      plugins.entries.telegram.enabled = true;
      channels.telegram = {
        enabled = true;
        tokenFile = "${openclawStateDir}/telegram-token";
        dmPolicy = "pairing";
        groupPolicy = "disabled";
      };
      tools.profile = "minimal";
    }
  );
  initializeOpenclaw = pkgs.writeShellScript "initialize-openclaw" ''
    set -eu
    cd ${lib.escapeShellArg openclawStateDir}
    umask 077

    if [ ! -e .env ]; then
      tmp=$(${pkgs.coreutils}/bin/mktemp .env.XXXXXXXX)
      trap '${pkgs.coreutils}/bin/rm -f "$tmp"' EXIT
      {
        printf 'OPENCLAW_GATEWAY_TOKEN='
        ${lib.getExe pkgs.openssl} rand -hex 32
      } > "$tmp"
      ${pkgs.coreutils}/bin/mv --no-clobber -- "$tmp" .env
    fi

    # Leave OpenClaw's config writable for model setup and later CLI changes.
    if [ ! -e openclaw.json ]; then
      ${pkgs.coreutils}/bin/install -m 600 ${openclawConfig} openclaw.json
    fi
  '';
in
{
  imports = [
    ./home/waybar.nix
    ./home/dotfiles.nix
    ./home/programs.nix
    ./home/sway.nix
  ];

  home = {
    username = "sway";
    homeDirectory = "/home/sway";
    stateVersion = "26.05";
    packages =
      with pkgs;
      [
        # quality of life
        ksnip
        rofi
        grim
        slurp
        wl-clipboard
        copyq

        # nixos
        fastfetch
        btop
        podman-compose

        # files
        (pkgs.thunar.override {
          thunarPlugins = [ pkgs.thunar-archive-plugin ];
        })
        xfconf
        file-roller

        # network
        curl
        bind
        networkmanagerapplet
        networkmanager_dmenu

        # bluetooth
        rofi-bluetooth
        playerctl

        # tools
        nixd
        nixfmt

        python312
        powershell
        git
        gh
        git-credential-keepassxc

        # kubectl
        # kubernetes-helm
        # fluxcd
        # istioctl

        azure-cli
        terraform
        tflint

        jsonnet
        jq
        yq

        antigravity-nix.packages.${pkgs.stdenv.hostPlatform.system}.google-antigravity-cli
        yt-dlp

        claude-code
        codex
        rtk

        # notes
        obsidian

        # defined in home/programs.nix
        # code
        # keepassxc
        # foot
        # defined in configuration.nix
        # helium
      ]
      ++ lib.optional (openclawPackage != null) openclawPackage
      ++ (lib.optional isLaptop pkgs.brightnessctl)
      ++ (lib.optionals (!isLaptop) [
        pkgs.android-studio
        pkgs.android-tools
        pkgs.jdk17
      ]);
  };

  systemd.user.services.openclaw-gateway = lib.mkIf (openclawPackage != null) {
    Unit = {
      Description = "OpenClaw gateway";
      ConditionPathExists = "${openclawStateDir}/telegram-token";
    };
    Service = {
      WorkingDirectory = openclawStateDir;
      ExecStartPre = initializeOpenclaw;
      ExecStart = "${lib.getExe' openclawPackage "openclaw"} gateway run";
      Restart = "on-failure";
      RestartSec = 5;
      UMask = "0077";
    };
    Install.WantedBy = [ "default.target" ];
  };
}
