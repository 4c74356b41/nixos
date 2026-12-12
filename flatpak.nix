{
  lib,
  pkgs,
  ...
}:

{
  services.flatpak = {
    enable = true;

    packages = [
      "org.telegram.desktop"
      "com.rtosta.zapzap"
      "org.mozilla.thunderbird_esr"
    ]
    # Edge has no ARM64 Linux build.
    ++ lib.optional pkgs.stdenv.hostPlatform.isx86_64 "com.microsoft.Edge";

    update = {
      onActivation = true;
      auto = {
        enable = true;
        onCalendar = "daily";
      };
    };
  };
}
