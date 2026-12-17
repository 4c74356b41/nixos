{
  config,
  lib,
  pkgs,
  ...
}:
let
  isMac = config.networking.hostName == "mac";
in
{
  services.flatpak = {
    enable = !isMac;

    packages = [
      "org.telegram.desktop"
      "com.rtosta.zapzap"
    ]
    # Edge and Thunderbird Flatpaks have no ARM64 Linux builds on Flathub.
    ++ lib.optionals pkgs.stdenv.hostPlatform.isx86_64 [
      "org.mozilla.thunderbird_esr"
      "com.microsoft.Edge"
    ];

    # Workaround for Aurora G18 GPU EIO fault in QtWebEngine's in-process GPU
    # thread (Chrome_InProcGp), which retires the GPU queue and pins a CPU core
    # at 100%+ (~10W SoC drain / 88C). Remove once upstream G18/Mesa fixes it.
    overrides = lib.mkIf isMac {
      "com.rtosta.zapzap".Environment = {
        QTWEBENGINE_CHROMIUM_FLAGS = "--disable-gpu --disable-gpu-compositing";
      };
    };

    update = {
      onActivation = true;
      auto = {
        enable = true;
        onCalendar = "daily";
      };
    };
  };

  # Wait for Wi-Fi/network before running boot-time Flatpak sync so it doesn't
  # fail once on DNS resolution and wait 60s to retry (unit is on default.target,
  # so it does not delay login/greetd).
  systemd.services.flatpak-managed-install = lib.mkIf (!isMac) {
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
  };
}
