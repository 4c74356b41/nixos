{
  inputs,
  pkgs,
  pkgsUnstable,
  ...
}:
{
  imports = [
    ./home/aerc.nix
    ./home/dotfiles.nix
    ./home/programs.nix
    ./home/sandbox.nix
    ./home/sway.nix
    ./home/waybar.nix
  ];

  home = {
    username = "sway";
    homeDirectory = "/home/sway";
    stateVersion = "26.05";
    sessionVariables.BROWSER = "helium";
    packages =
      with pkgs;
      [
        # quality of life
        rofi
        grim
        slurp
        wl-clipboard
        copyq

        # nixos
        btop
        podman-compose

        # files
        (thunar.override {
          thunarPlugins = [ thunar-archive-plugin ];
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
        python312
        powershell
        git
        gh
        git-credential-keepassxc

        # withImmutableConfig = false: the default (true) strips pip from the
        # Python env and makes ~/.azure read-only, so `az extension add` fails.
        (azure-cli.override { withImmutableConfig = false; })
        terraform
        tflint

        jsonnet
        jq
        yq

        inputs.antigravity-nix.packages.${pkgs.stdenv.hostPlatform.system}.google-antigravity-cli

        # notes
        obsidian
      ]
      ++ (with pkgsUnstable; [
        yt-dlp
        claude-code
        codex
        rtk
      ]);
  };

  xdg.configFile."mimeapps.list".force = true;
  xdg.mimeApps = {
    enable = true;
    defaultApplications = {
      "text/html" = "helium.desktop";
      "x-scheme-handler/http" = "helium.desktop";
      "x-scheme-handler/https" = "helium.desktop";
      "x-scheme-handler/about" = "helium.desktop";
      "x-scheme-handler/unknown" = "helium.desktop";
    };
  };
}
