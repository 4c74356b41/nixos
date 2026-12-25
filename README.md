# nixos

Personal NixOS + Home Manager flake (Sway, `pwsh`, KeePassXC, bwrap-sandboxed apps) for two hosts:

- **`desktop`** (`x86_64-linux`): workstation (`openclaw`, `balancio-serve` over Tailscale Serve)
- **`mac`** (`aarch64-linux`): Apple Silicon MacBook running `nixos-aurora` (`kanshi` 1/2/3-screen profiles, `hyprlock` Touch ID, `ollama-vulkan`)

## Layout

- `flake.nix` — inputs and `desktop` / `mac` host definitions
- `configuration.nix` — shared NixOS system configuration
- `home.nix`, `home/` — shared Home Manager config (`sway`, `hud`, `sandbox`, `aerc`, `programs`, `dotfiles`)
- `desktop/`, `mac/` — host-specific modules, hardware config, and patches
- `scripts/` — session/setup helper scripts

## Commands

```powershell
# Rebuild current host (or use profile helper: nxsswitch)
nixos-rebuild switch --sudo --flake .#mac
nixos-rebuild switch --sudo --flake .#desktop

# Update flake inputs (or use profile helper: nxsflake)
nix flake update

# Sync repo via KeePassXC/gh token (profile helpers)
nixpull
nixpush
```

## One-Time Setup Notes

- **KeePassXC**: enable **Tools → Settings → Secret Service Integration** and expose the secret group (used by `gh`, VS Code, `aerc`/`mail-sync`, and `git-credential-keepassxc`).
- **OneDrive**: run `onedrive` interactively once to generate `~/.config/onedrive/refresh_token` before the user service starts.
- **Apple Silicon (`mac`)**: `aurora` intentionally does **not** follow `nixpkgs` so kernel and Mesa hit Aurora's binary cache.
