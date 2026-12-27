# Nix Configurations

My declarative system configurations, managed through a single Nix flake for both macOS and NixOS.

| Host | Machine | Platform | Configuration |
| --- | --- | --- | --- |
| `mbp` | MacBook Pro (Apple Silicon) | `aarch64-darwin` | `/etc/nix-darwin` |
| `pi` | Raspberry Pi 4 | `aarch64-linux` | `/etc/nixos` |

## Installation

The same installer works on both machines. It detects the operating system and applies the appropriate configuration.

### Prerequisites

- macOS or NixOS already installed.
- An internet connection, `curl`, Bash and sudo access.
- The configured user account: `adrien` on macOS, or `pi` on NixOS.
- The encrypted age identity and GPG backup.

Place the following files together in a directory of your choice:

```text
bootstrap/
├── age.key.tar.gz.gpg
└── gpg-backup.tar.gz.gpg
```

Open an interactive terminal in that directory and run:

```sh
curl -fsSLo install.sh https://raw.githubusercontent.com/To999999999/nix-configs/main/installation/install.sh && chmod +x install.sh && ./install.sh
```

**Run this as your normal user, not as root.** The installer uses `sudo` internally when necessary. It will ask for the relevant passphrases and confirmations during setup.

### What the installer does

1. Detects the host and selects the corresponding configuration.
2. Installs Nix on macOS if necessary and prepares temporary bootstrap tools.
3. Restores the existing age identity to `/etc/sops/age.key`.
4. Makes the encrypted GPG archive available in the user's home directory.
5. Clones this repository into `/etc/nix-darwin` or `/etc/nixos`.
6. Sets configuration ownership to the normal user.
7. Checks the Pi's root filesystem before activation.
8. Rebuilds the system and completes GPG and password-store setup when needed.

An existing checkout of this repository is reused without discarding local changes. Other existing configurations are backed up with confirmation, and a different existing age identity is never overwritten automatically.

If no GPG backup is available, a YubiKey can be used instead through the GPG setup process.

> [!IMPORTANT]
> On a fresh Raspberry Pi installation, the root filesystem UUID may have changed. If the hardware check fails, review the hardware module imported by `hosts/pi.nix`, check the external storage UUID and network interface, and rerun the installer. Prefer a local console for the first switch because the configuration manages networking and SSH.

## Repository structure

```text
.
├── flake.nix
├── flake.lock
├── .sops.yaml
├── hosts/
│   ├── mbp.nix
│   └── pi.nix
├── modules/
│   ├── common/
│   ├── darwin/
│   │   └── casks/
│   └── nixos/
├── secrets/
└── installation/
    └── install.sh
```

- **`hosts/`** — machine-specific configuration and module imports.
- **`modules/common/`** — shared packages, dotfiles, GPG, pass, Zsh and Neovim.
- **`modules/darwin/`** — macOS-specific configuration and Homebrew integration.
- **`modules/nixos/`** — Raspberry Pi services, including WireGuard, AdGuard Home, NFS, storage and fan control.
- **`secrets/`** — SOPS-encrypted configuration.
- **`installation/`** — initial bootstrap and tasks outside the declarative Nix configuration.
- **`flake.lock`** — pinned revisions of the flake inputs.

## Rebuilding

After the initial installation, the flake manages the system.

### macOS

```sh
cd /etc/nix-darwin
sudo darwin-rebuild switch --flake .#mbp
```

Or use the `darwin` shell function provided by the dotfiles.

### NixOS

```sh
cd /etc/nixos
sudo nixos-rebuild switch --flake .#pi
```

To build the Pi configuration without activating it:

```sh
sudo nixos-rebuild build --flake .#pi
```

## Maintenance

Pull changes from the repository:

```sh
git pull --ff-only
```

Evaluate the Pi configuration without building or activating it, including from the Mac:

```sh
nix eval --raw .#nixosConfigurations.pi.config.system.build.toplevel.drvPath
```

Update flake inputs intentionally:

```sh
nix flake update
```

Review and commit the updated lock file after testing. Newly created modules must be tracked by Git before Nix flake evaluation can access them. Keep each host's `system.stateVersion` unchanged during ordinary updates.

## Secrets and recovery

SOPS-encrypted YAML files are stored in Git. Private keys and backup archives are kept separately.

Both hosts use the age identity at:

```text
/etc/sops/age.key
```

To create an encrypted backup of the existing identity on an already configured machine:

```sh
umask 077
set -o pipefail
export GPG_TTY="$(tty)"
sudo -v

sudo tar -czf - -C /etc/sops age.key |
  gpg --pinentry-mode loopback --symmetric --cipher-algo AES256 \
    --output age.key.tar.gz.gpg
```

Verify the backup without displaying the private key:

```sh
gpg --pinentry-mode loopback --no-symkey-cache \
  --decrypt age.key.tar.gz.gpg | tar -tzf -
```

Keep the encrypted age and GPG backups outside the public repository. Restoring the existing age identity allows SOPS to decrypt the current secrets; generating a new identity does not.

---

The installer handles the initial bootstrap. The Nix flake remains the source of truth for the system configuration.
