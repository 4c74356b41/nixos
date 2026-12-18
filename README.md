# nixos

Personal NixOS + Home Manager flake for two hosts:
- **`desktop`** (`x86_64-linux`): dual-monitor workstation (OpenClaw + Balancio)
- **`mac`** (`aarch64-linux`): Apple Silicon MacBook running `nixos-aurora` (Sway + `kanshi` 1/2/3-screen profiles + Touch ID via `hyprlock`)

## Common Commands

```bash
# Rebuild current host
sudo nixos-rebuild switch --flake .#mac
sudo nixos-rebuild switch --flake .#desktop

# Update flake inputs
nix flake update
```

## Manual / One-Time Setup Notes

- **KeePassXC Secret Service (FDO Secrets)**:
  - Open KeePassXC → **Tools → Settings → Secret Service Integration** → enable it and expose your secret group.
  - Used by `gh` (`gh:github.com`), VS Code (`password-store = "gnome-libsecret"`), and `aerc`/`mail-sync` (mail entries in the exposed group).
- **Apple Silicon (`mac`)**:
  - `aurora` input is intentionally **not** set to `follows = "nixpkgs"` so Aurora's binary cache hits for kernel and Mesa instead of building locally.
- **Desktop-only services**:
  - `openclaw` (`home/openclaw.nix`) and `balancio-serve` are imported only in `desktop/default.nix`.
