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
    ./home/hud.nix
    ./home/programs.nix
    ./home/sandbox.nix
    ./home/sway.nix
  ];

  services.polkit-gnome.enable = true;

  home = {
    username = "sway";
    homeDirectory = "/home/sway";
    stateVersion = "26.05";
    sessionVariables.BROWSER = "helium";
    pointerCursor = {
      enable = true;
      package = pkgs.adwaita-icon-theme;
      name = "Adwaita";
      size = 24;
      sway.enable = true;
      gtk.enable = true;
      x11.enable = true;
    };
    packages =
      with pkgs;
      [
        # quality of life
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
        wifitui

        # bluetooth
        bluetui
        playerctl

        # tools
        python3
        powershell
        git
        gh
        git-credential-keepassxc

        # withImmutableConfig = false: the default (true) strips pip from the
        # Python env and makes ~/.azure read-only, so `az extension add` fails.
        (azure-cli.override { withImmutableConfig = false; })
        terraform
        tflint
        open-policy-agent
        conftest

        jsonnet
        jq
        yq

        inputs.antigravity-nix.packages.${pkgs.stdenv.hostPlatform.system}.google-antigravity-cli
        inputs.omp.packages.${pkgs.stdenv.hostPlatform.system}.omp
      ]
      ++ (with pkgsUnstable; [
        yt-dlp
        # claude-code
        # codex
        rtk
      ]);
  };

  xdg.configFile."mimeapps.list".force = true;
  xdg.mimeApps = {
    enable = true;
    defaultApplications = {
      "application/pdf" = "helium.desktop";
      "text/html" = "helium.desktop";
      "x-scheme-handler/http" = "helium.desktop";
      "x-scheme-handler/https" = "helium.desktop";
      "x-scheme-handler/about" = "helium.desktop";
      "x-scheme-handler/unknown" = "helium.desktop";
    };
  };
}
