# Copy of /etc/nixos/machine.nix as the Aurora installer writes it for the
# "minimal" profile (aurora-silicon/nixos-aurora images/layouts.json). The
# filesystem identities are fixed per profile; if the Mac's own
# /etc/nixos/machine.nix differs, use the Mac's version.
{ lib, ... }:
{
  aurora.desktop = "minimal";
  system.stateVersion = "26.05";
  aurora.imageLayout = lib.mkForce {
    rootUUID = "3e38403c-c023-5cd8-ad8a-2b5201ea9a1e";
    bootUUID = "8fa8c04c-7c24-55db-bbf5-5b077e43a6a5";
    efiUUID = "1F0F-7CA6";
  };
}
