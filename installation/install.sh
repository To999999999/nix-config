#!/usr/bin/env bash
set -euo pipefail
umask 077

# -----------------------------------------------------------------------------
# Configuration
# -----------------------------------------------------------------------------

# Usage: ./install.sh [repository-url]
REPOSITORY_URL="${1:-https://github.com/To999999999/nix-config.git}"

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
SCRIPT_PATH="$SCRIPT_DIR/$(basename -- "${BASH_SOURCE[0]}")"

AGE_BACKUP="$SCRIPT_DIR/age.key.tar.gz.gpg"
GPG_BACKUP="$SCRIPT_DIR/gpg-backup.tar.gz.gpg"

AGE_DIR="/etc/sops"
AGE_KEY="$AGE_DIR/age.key"
GPG_BACKUP_DEST="$HOME/gpg-backup.tar.gz.gpg"

NIX_FEATURES="nix-command flakes"

TEMP_DIR=""
HOST=""
CONFIG_DIR=""
EXPECTED_USER=""
NIXPKGS_URL=""

# -----------------------------------------------------------------------------
# Utilities
# -----------------------------------------------------------------------------

msg() {
  printf '\n==> %s\n' "$*"
}

warn() {
  printf '\nWarning: %s\n' "$*" >&2
}

die() {
  printf '\nError: %s\n' "$*" >&2
  exit 1
}

have() {
  command -v "$1" >/dev/null 2>&1
}

confirm() {
  local answer

  read -r -p "$1 [y/N] " answer

  case "$answer" in
    y|Y|yes|YES) return 0 ;;
    *) return 1 ;;
  esac
}

cleanup() {
  if [[ -n "$TEMP_DIR" && -d "$TEMP_DIR" ]]; then
    rm -rf -- "$TEMP_DIR"
  fi
}

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

# -----------------------------------------------------------------------------
# Detect the machine
# -----------------------------------------------------------------------------

detect_host() {
  case "$(uname -s)" in
    Darwin)
      [[ "$(uname -m)" == "arm64" ]] ||
        die "This configuration targets an Apple Silicon Mac."

      HOST="mbp"
      CONFIG_DIR="/etc/nix-darwin"
      EXPECTED_USER="adrien"
      NIXPKGS_URL="github:NixOS/nixpkgs/nixpkgs-unstable"
      ;;

    Linux)
      [[ -r /etc/os-release ]] &&
        grep -Eq '^ID="?nixos"?$' /etc/os-release ||
        die "This script expects NixOS, not a generic Linux distribution."

      [[ "$(uname -m)" == "aarch64" ]] ||
        die "This configuration targets an ARM64 Raspberry Pi."

      HOST="pi"
      CONFIG_DIR="/etc/nixos"
      EXPECTED_USER="pi"
      NIXPKGS_URL="github:NixOS/nixpkgs/nixos-unstable"
      ;;

    *)
      die "Unsupported operating system."
      ;;
  esac

  [[ "$(id -un)" == "$EXPECTED_USER" ]] ||
    die "Run this script as $EXPECTED_USER, not $(id -un)."

  msg "Detected $HOST; configuration directory: $CONFIG_DIR"
}

# -----------------------------------------------------------------------------
# Install Nix if necessary
# -----------------------------------------------------------------------------

load_nix_environment() {
  if have nix; then
    return
  fi

  # The Nix installer may have run without updating this shell.
  if [[ -r /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh ]]; then
    set +u
    # shellcheck disable=SC1091
    source /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh
    set -u
  fi
}

ensure_nix() {
  load_nix_environment

  if have nix; then
    msg "Nix is already installed."
    return
  fi

  [[ "$HOST" == "mbp" ]] || die "Nix is missing on NixOS."

  confirm "Install Nix using the official multi-user installer?" ||
    die "Nix is required."

  have curl || die "curl is required to download the Nix installer."

  msg "Installing Nix..."
  TEMP_DIR="$(mktemp -d)"

  curl --fail --silent --show-error --location \
    https://nixos.org/nix/install \
    --output "$TEMP_DIR/nix-install.sh"

  /bin/sh "$TEMP_DIR/nix-install.sh" --daemon

  cleanup
  TEMP_DIR=""

  load_nix_environment
  have nix || die "Nix is not available yet. Open a new terminal and rerun."
}

# -----------------------------------------------------------------------------
# Make temporary bootstrap tools available
# -----------------------------------------------------------------------------

ensure_tools() {
  # Use a Nix shell so Git, GPG and age are available even on a fresh machine.
  # Nothing is installed into the user's permanent Nix profile.
  if [[ "${NIX_BOOTSTRAP_TOOLS:-}" != "1" ]]; then
    msg "Preparing temporary bootstrap tools..."

    export NIX_BOOTSTRAP_TOOLS=1

    exec nix --extra-experimental-features "$NIX_FEATURES" shell \
      "$NIXPKGS_URL#git" \
      "$NIXPKGS_URL#gnupg" \
      "$NIXPKGS_URL#age" \
      --command bash "$SCRIPT_PATH" "$REPOSITORY_URL"
  fi

  local tool

  for tool in git gpg age-keygen tar sudo; do
    have "$tool" || die "Missing bootstrap tool: $tool"
  done
}

# -----------------------------------------------------------------------------
# Restore the age identity
# -----------------------------------------------------------------------------

restore_age_key() {
  msg "Restoring SOPS age identity..."

  if [[ ! -f "$AGE_BACKUP" ]]; then
    if sudo test -f "$AGE_KEY"; then
      ! sudo test -L "$AGE_KEY" || die "Age identity must not be a symlink."
      sudo "$(command -v age-keygen)" -y "$AGE_KEY" >/dev/null
      sudo chown root "$AGE_KEY"
      sudo chmod 600 "$AGE_KEY"
      msg "An age identity is already installed; skipping restore."
      return
    fi

    die "Missing encrypted age backup: $AGE_BACKUP"
  fi

  # Extract only the expected archive member to a private temporary file.
  # The pipeline never prints the private key or writes an unencrypted tarball.
  local recovered_key="$TEMP_DIR/age.key"

  gpg --pinentry-mode loopback --decrypt "$AGE_BACKUP" |
    tar -xzOf - age.key > "$recovered_key"

  # Check that the decrypted file is a valid native age identity.
  age-keygen -y "$recovered_key" >/dev/null

  # Never replace a different working age identity automatically.
  if sudo test -e "$AGE_KEY" || sudo test -L "$AGE_KEY"; then
    sudo test -f "$AGE_KEY" && ! sudo test -L "$AGE_KEY" ||
      die "Existing age identity is not a regular file: $AGE_KEY"

    if ! sudo cmp -s "$recovered_key" "$AGE_KEY"; then
      die "A different age identity already exists at $AGE_KEY."
    fi

    msg "The existing age identity matches the backup."
  else
    sudo install -d -m 700 "$AGE_DIR"
    sudo install -m 600 "$recovered_key" "$AGE_KEY"
    msg "Age identity installed at $AGE_KEY."
  fi

  sudo chown root "$AGE_KEY"
  sudo chmod 600 "$AGE_KEY"

  # Remove the temporary plaintext key as soon as possible.
  rm -f -- "$recovered_key"
}

# -----------------------------------------------------------------------------
# Prepare the encrypted GPG backup
# -----------------------------------------------------------------------------

prepare_gpg_backup() {
  msg "Preparing the GPG backup..."

  # GPG restoration is handled by the configuration's setup-gpg command.
  # Keep the archive encrypted until that command actually needs it.
  if [[ ! -f "$GPG_BACKUP" ]]; then
    if [[ -f "$GPG_BACKUP_DEST" ]]; then
      msg "GPG backup already available in the home directory."
    else
      warn "No GPG backup found. A YubiKey may be required instead."
    fi

    return
  fi

  if [[ -e "$GPG_BACKUP_DEST" || -L "$GPG_BACKUP_DEST" ]]; then
    [[ -f "$GPG_BACKUP_DEST" && ! -L "$GPG_BACKUP_DEST" ]] ||
      die "GPG backup destination is not a regular file."

    cmp -s "$GPG_BACKUP" "$GPG_BACKUP_DEST" ||
      die "A different GPG backup already exists at $GPG_BACKUP_DEST."
  else
    install -m 600 "$GPG_BACKUP" "$GPG_BACKUP_DEST"
  fi

  chmod 600 "$GPG_BACKUP_DEST"
  msg "Encrypted GPG backup available at $GPG_BACKUP_DEST."
}

# -----------------------------------------------------------------------------
# Install the flake
# -----------------------------------------------------------------------------

normalize_repository_url() {
  local url="${1%/}"
  url="${url%.git}"

  # Treat HTTPS and SSH URLs for this GitHub repository equivalently.
  case "$url" in
    git@github.com:*)
      url="https://github.com/${url#git@github.com:}"
      ;;
    ssh://git@github.com/*)
      url="https://github.com/${url#ssh://git@github.com/}"
      ;;
  esac

  printf '%s\n' "$url"
}

install_configuration() {
  msg "Installing the Nix configuration..."

  # Reuse an existing checkout without discarding local changes.
  # Read the Git config directly, even if the checkout is still root-owned.
  if [[ ! -L "$CONFIG_DIR" ]] &&
     sudo test -d "$CONFIG_DIR/.git" &&
     sudo test -f "$CONFIG_DIR/flake.nix"; then
    local current_remote

    current_remote="$(
      sudo "$(command -v git)" config \
        --file "$CONFIG_DIR/.git/config" \
        --get remote.origin.url 2>/dev/null || true
    )"

    if [[ "$(normalize_repository_url "$current_remote")" == "$(normalize_repository_url "$REPOSITORY_URL")" ]]; then
      msg "Configuration already cloned; keeping the existing checkout."
      return
    fi
  fi

  # Clone first, so a failed network request cannot displace the old config.
  local checkout="$TEMP_DIR/configuration"
  local backup=""

  git clone -- "$REPOSITORY_URL" "$checkout"

  [[ -f "$checkout/flake.nix" && -f "$checkout/hosts/$HOST.nix" ]] ||
    die "The repository does not contain the expected flake and host file."

  if [[ -e "$CONFIG_DIR" || -L "$CONFIG_DIR" ]]; then
    backup="$CONFIG_DIR.backup.$(date +%Y%m%d-%H%M%S)"

    [[ ! -e "$backup" && ! -L "$backup" ]] ||
      die "Backup destination already exists: $backup"

    confirm "Back up the existing configuration to $backup?" ||
      die "Existing configuration left untouched."

    sudo mv -- "$CONFIG_DIR" "$backup"
  fi

  if ! sudo mv -- "$checkout" "$CONFIG_DIR"; then
    if [[ -n "$backup" && ! -e "$CONFIG_DIR" && ! -L "$CONFIG_DIR" ]]; then
      sudo mv -- "$backup" "$CONFIG_DIR"
    fi

    die "Could not install the new configuration."
  fi

  msg "Configuration installed at $CONFIG_DIR."
}

# -----------------------------------------------------------------------------
# Configuration ownership
# -----------------------------------------------------------------------------

fix_configuration_ownership() {
  msg "Setting configuration ownership..."

  [[ -d "$CONFIG_DIR" && ! -L "$CONFIG_DIR" ]] ||
    die "Expected a real configuration directory at $CONFIG_DIR."

  # Own the repository, including .git, without following symbolic links.
  # The root-owned SOPS key is outside this directory and is not affected.
  sudo chown -R -h -P "$(id -u):$(id -g)" "$CONFIG_DIR"
}

# -----------------------------------------------------------------------------
# Check the Pi's hardware before activating it
# -----------------------------------------------------------------------------

check_pi_hardware() {
  [[ "$HOST" == "pi" ]] || return 0

  msg "Checking the Pi's root filesystem..."

  local configured_device
  local current_device

  configured_device="$(
    nix --extra-experimental-features "$NIX_FEATURES" eval --raw \
      "$CONFIG_DIR#nixosConfigurations.pi.config.fileSystems.\"/\".device"
  )"

  current_device="$(findmnt -n -o SOURCE /)"

  if [[ ! -b "$configured_device" || ! -b "$current_device" ]] ||
     [[ "$(readlink -f "$configured_device")" != "$(readlink -f "$current_device")" ]]; then
    warn "Configured root device: $configured_device"
    warn "Current root device:    $current_device"
    warn "Inspect: sudo nixos-generate-config --show-hardware-config"
    die "Update the Pi hardware module imported by hosts/pi.nix, then rerun."
  fi

  msg "The configured root device matches the running system."
  warn "Also check the external storage UUID and network interface before switching."

  confirm "Proceed with the Pi configuration?" ||
    die "Configuration installed, but not activated."
}

# -----------------------------------------------------------------------------
# Rebuild the system
# -----------------------------------------------------------------------------

rebuild_system() {
  msg "Rebuilding $HOST..."

  # Keep the current directory predictable for GPG backup discovery.
  cd "$HOME"

  case "$HOST" in
    mbp)
      if have darwin-rebuild; then
        sudo "$(command -v darwin-rebuild)" switch \
          --flake "$CONFIG_DIR#$HOST"
      else
        # First installation: use the nix-darwin input pinned by this flake.
        sudo "$(command -v nix)" \
          --extra-experimental-features "$NIX_FEATURES" \
          run --inputs-from "$CONFIG_DIR" nix-darwin#darwin-rebuild -- \
          switch --flake "$CONFIG_DIR#$HOST"
      fi
      ;;

    pi)
      # Explicitly enable flakes for the first rebuild of a fresh NixOS install.
      sudo env NIX_CONFIG="extra-experimental-features = $NIX_FEATURES" \
        "$(command -v nixos-rebuild)" switch \
        --flake "$CONFIG_DIR#$HOST"
      ;;
  esac
}

# -----------------------------------------------------------------------------
# Finish user-level configuration
# -----------------------------------------------------------------------------

finish_user_setup() {
  msg "Checking GPG and password-store setup..."

  # Make newly installed system commands visible without restarting the shell.
  export PATH="/run/current-system/sw/bin:$PATH"

  cd "$HOME"

  # Darwin may already have restored the keys during activation.
  # NixOS normally requires an explicit setup-gpg invocation.
  local secret_keys

  secret_keys="$(gpg --with-colons --list-secret-keys 2>/dev/null)" ||
    die "Could not inspect GPG keys. Run setup-gpg from your home directory."

  if ! grep -q '^sec:' <<< "$secret_keys"; then
    if have setup-gpg; then
      setup-gpg
    else
      warn "setup-gpg is not available. Complete GPG setup manually."
      return
    fi
  else
    msg "GPG secret keys are already present."
  fi

  # A child setup-gpg process cannot export its environment to this script.
  # Preserve a usable forwarded SSH agent; otherwise use the local GPG agent.
  gpgconf --launch gpg-agent
  if [[ -z "${SSH_AUTH_SOCK:-}" || ! -S "$SSH_AUTH_SOCK" ]]; then
    local agent_socket
    agent_socket="$(gpgconf --list-dirs agent-ssh-socket)"
    if [[ -S "$agent_socket" ]]; then
      export SSH_AUTH_SOCK="$agent_socket"
    fi
  fi
  gpg-connect-agent updatestartuptty /bye >/dev/null 2>&1 || true

  if [[ -d "$HOME/.password-store/.git" ]]; then
    msg "Password store already exists."
  elif have setup-pass; then
    setup-pass
  else
    warn "setup-pass is not available. Complete password-store setup manually."
  fi
}

# -----------------------------------------------------------------------------
# Configure Git push URLs
# -----------------------------------------------------------------------------

configure_git_push_urls() {
  msg "Configuring Git repositories for SSH pushes..."

  local directory
  local origin
  local repository
  local push_url

  for directory in "$CONFIG_DIR" "$HOME/dotfiles"; do
    if [[ ! -d "$directory/.git" ]]; then
      warn "Repository not found at $directory; skipping."
      continue
    fi

    if ! origin="$(git -C "$directory" config --get remote.origin.url)"; then
      warn "No origin remote configured for $directory; skipping."
      continue
    fi

    repository="$(normalize_repository_url "$origin")"

    # Derive the SSH URL from the existing origin so custom GitHub
    # repositories and forks work too.
    case "$repository" in
      https://github.com/*/*)
        push_url="git@github.com:${repository#https://github.com/}.git"

        # Keep the existing fetch URL unchanged.
        git -C "$directory" remote set-url --push origin "$push_url"

        msg "SSH push URL configured for $directory."
        ;;

      *)
        warn "Not a GitHub origin for $directory; leaving it unchanged."
        ;;
    esac
  done
}

# -----------------------------------------------------------------------------
# Main
# -----------------------------------------------------------------------------

main() {
  [[ "$#" -le 1 ]] ||
    die "Usage: $0 [repository-url]"

  [[ "$(id -u)" -ne 0 ]] ||
    die "Run as your normal user. The script uses sudo when necessary."

  [[ -t 0 ]] || die "Run this script in an interactive terminal."

  detect_host
  ensure_nix
  ensure_tools

  export GPG_TTY="$(tty)"

  TEMP_DIR="$(mktemp -d)"
  sudo -v

  # If the script was launched from a configuration directory that gets moved,
  # do not leave the shell's working directory inside that old checkout.
  cd "$HOME"

  restore_age_key
  prepare_gpg_backup
  install_configuration
  fix_configuration_ownership
  check_pi_hardware
  rebuild_system
  finish_user_setup
  configure_git_push_urls

  msg "System rebuild completed."
  msg "Open a new terminal to load your updated shell environment."
  msg "If a user-setup command was unavailable, complete it manually."
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  main "$@"
fi

