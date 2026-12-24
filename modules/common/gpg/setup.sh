#!/usr/bin/env bash

set -euo pipefail
umask 077

# -----------------------------------------------------------------------------
# Configuration
# -----------------------------------------------------------------------------

BACKUP_ARCHIVE="$PWD/gpg-backup.tar.gz.gpg"

SECRET_KEYS_FILE="secret-keys-backup.asc"
SECRET_SUBKEYS_FILE="secret-subkeys-backup.asc"
OWNERTRUST_FILE="ownertrust.txt"

PUBLIC_KEY_FILE="${GPG_PUBLIC_KEY_FILE:?Missing public key path}"
HOST_OS="${GPG_HOST_OS:?Missing host operating system}"

GIT_NAME="Adrien"
GIT_EMAIL="96784564+To999999999@users.noreply.github.com"

GNUPGHOME="${GNUPGHOME:-$HOME/.gnupg}"
export GNUPGHOME

TEMP_DIR=""
SSH_ENABLED=false

# -----------------------------------------------------------------------------
# Utility functions
# -----------------------------------------------------------------------------

msg() {
    printf '\n==> %s\n' "$*"
}

warn() {
    printf '\nWARNING: %s\n' "$*" >&2
}

die() {
    printf '\nERROR: %s\n' "$*" >&2
    exit 1
}

cleanup() {
    if [[ -n "$TEMP_DIR" ]]; then
        rm -rf -- "$TEMP_DIR"
    fi
}

ask_yes_no() {
    local answer

    printf '\n%s [y/N]: ' "$1"
    read -r answer || return 1

    case "$answer" in
        y|Y|yes|YES)
            return 0
            ;;
        *)
            return 1
            ;;
    esac
}

update_gpg_tty() {
    if tty -s; then
        export GPG_TTY="$(tty)"

        gpg-connect-agent updatestartuptty /bye >/dev/null
    fi
}

trap cleanup EXIT

# -----------------------------------------------------------------------------
# Preparation
# -----------------------------------------------------------------------------

[[ -t 0 ]] ||
    die "GPG setup requires an interactive terminal."

[[ -r "$PUBLIC_KEY_FILE" ]] ||
    die "Cannot read public key: $PUBLIC_KEY_FILE"

mkdir -p "$GNUPGHOME"
chmod 700 "$GNUPGHOME"

gpgconf --launch gpg-agent
update_gpg_tty

# Identify the primary key corresponding to our public key file.
FINGERPRINT="$(
    gpg --with-colons --show-keys "$PUBLIC_KEY_FILE" |
        awk -F: '$1 == "fpr" && !found {
            print $10
            found = 1
        }'
)"

[[ -n "$FINGERPRINT" ]] ||
    die "Could not identify the GPG key fingerprint."

# -----------------------------------------------------------------------------
# Restore keys from encrypted backup
# -----------------------------------------------------------------------------

restore_backup() {
    local secret_file

    msg "Encrypted GPG backup found."

    TEMP_DIR="$(mktemp -d)"

    msg "Decrypting backup..."

    gpg --decrypt "$BACKUP_ARCHIVE" \
        > "$TEMP_DIR/gpg-backup.tar.gz"

    msg "Extracting backup..."

    tar \
        --extract \
        --gzip \
        --file "$TEMP_DIR/gpg-backup.tar.gz" \
        --directory "$TEMP_DIR" \
        --no-same-owner \
        --no-same-permissions

    # Preserve the original backup selection logic.
    if [[ -f "$TEMP_DIR/$SECRET_KEYS_FILE" ]]; then

        secret_file="$TEMP_DIR/$SECRET_KEYS_FILE"

        warn "Importing full secret keys."

        warn "This includes the primary secret key."

    elif [[ -f "$TEMP_DIR/$SECRET_SUBKEYS_FILE" ]]; then

        secret_file="$TEMP_DIR/$SECRET_SUBKEYS_FILE"

        msg "Importing secret subkeys only."

    else
        die "No secret keys found in the backup."
    fi

    msg "Importing secret key material..."

    gpg --import "$secret_file"

    # Restore ownertrust when available.
    if [[ -f "$TEMP_DIR/$OWNERTRUST_FILE" ]]; then

        msg "Restoring ownertrust..."

        gpg --import-ownertrust "$TEMP_DIR/$OWNERTRUST_FILE"

    else
        warn "No ownertrust file found; continuing without it."
    fi

    # Remove decrypted backup files immediately.
    cleanup
    TEMP_DIR=""
}

# -----------------------------------------------------------------------------
# Set up keys using an OpenPGP smartcard
# -----------------------------------------------------------------------------

setup_smartcard() {
    msg "No encrypted backup found."

    msg "Using the OpenPGP smartcard instead."

    gpg --import "$PUBLIC_KEY_FILE"

    msg "Detecting smartcard..."

    if ! gpg --card-status; then
        die "Cannot access smartcard. Insert it and try again."
    fi
}

# -----------------------------------------------------------------------------
# Find the authentication subkey
# -----------------------------------------------------------------------------

get_auth_keygrip() {
    gpg \
        --with-colons \
        --with-keygrip \
        --list-secret-keys "$FINGERPRINT" |
        awk -F: '
            $1 == "ssb" {
                auth = ($12 ~ /a/ && $15 != "#")
            }

            $1 == "grp" && auth && !found {
                print $10
                found = 1
            }
        '
}

# -----------------------------------------------------------------------------
# Configure SSH authentication through GPG
# -----------------------------------------------------------------------------

configure_ssh() {
    local auth_keygrip
    local response
    local agent_config="$GNUPGHOME/gpg-agent.conf"

    if ! ask_yes_no "Enable SSH authentication using your GPG key?"; then
        msg "Skipping SSH configuration."
        return
    fi

    auth_keygrip="$(get_auth_keygrip)"

    [[ -n "$auth_keygrip" ]] ||
        die "Could not find an authentication subkey."

    # On NixOS, SSH support is already managed by gpg.nix.
    if [[ "$HOST_OS" == "darwin" ]]; then

        if ! grep -Eq \
            '^[[:space:]]*enable-ssh-support[[:space:]]*$' \
            "$agent_config" 2>/dev/null; then

            if [[ -L "$agent_config" ]]; then
                die "Add enable-ssh-support to your managed gpg-agent.conf."
            fi

            printf '\nenable-ssh-support\n' >> "$agent_config"

            chmod 600 "$agent_config"
        fi

        # Restart during explicit setup, not during normal rebuilds.
        msg "Restarting gpg-agent..."

        gpgconf --kill gpg-agent
    fi

    gpgconf --launch gpg-agent
    update_gpg_tty

    # Register the authentication subkey with the SSH agent.
    msg "Registering authentication subkey: $auth_keygrip"

    response="$(
        gpg-connect-agent \
            "KEYATTR --set $auth_keygrip Use-for-ssh: true" \
            /bye
    )" || die "Could not communicate with gpg-agent."

    if ! grep -Eq '^OK([[:space:]]|$)' <<< "$response" ||
        grep -Eq '^ERR([[:space:]]|$)' <<< "$response"; then

        die "Could not register authentication subkey: $response"
    fi

    gpgconf --reload gpg-agent

    # Use the local GPG agent for this script only.
    export SSH_AUTH_SOCK="$(gpgconf --list-dirs agent-ssh-socket)"

    [[ -S "$SSH_AUTH_SOCK" ]] ||
        die "SSH agent socket does not exist: $SSH_AUTH_SOCK"

    msg "Available SSH public keys:"

    ssh-add -L ||
        die "The SSH agent is not exposing any identities."

    SSH_ENABLED=true
}

# -----------------------------------------------------------------------------
# Configure Git identity
# -----------------------------------------------------------------------------

configure_git() {
    local existing_name
    local existing_email
    local gitconfig
    local xdg_gitconfig
    local backup

    existing_name="$(
        git config --global --get user.name 2>/dev/null || true
    )"

    existing_email="$(
        git config --global --get user.email 2>/dev/null || true
    )"

    # Nothing to do if already configured correctly.
    if [[ "$existing_name" == "$GIT_NAME" ]] &&
        [[ "$existing_email" == "$GIT_EMAIL" ]]; then

        msg "Git identity already configured correctly."
        return
    fi

    printf '\nCurrent Git identity:\n'
    printf '  Name:  %s\n' "${existing_name:-<unset>}"
    printf '  Email: %s\n' "${existing_email:-<unset>}"

    printf '\nDesired Git identity:\n'
    printf '  Name:  %s\n' "$GIT_NAME"
    printf '  Email: %s\n' "$GIT_EMAIL"

    if ! ask_yes_no "Update your global Git identity?"; then
        msg "Skipping Git identity configuration."
        return
    fi

    # Determine which global configuration file Git will use.
    gitconfig="$HOME/.gitconfig"
    xdg_gitconfig="${XDG_CONFIG_HOME:-$HOME/.config}/git/config"

    if [[ -n "${GIT_CONFIG_GLOBAL:-}" ]]; then

        gitconfig="$GIT_CONFIG_GLOBAL"

    elif [[ ! -e "$gitconfig" && ! -L "$gitconfig" ]] &&
        [[ -e "$xdg_gitconfig" || -L "$xdg_gitconfig" ]]; then

        gitconfig="$xdg_gitconfig"
    fi

    # Do not modify a configuration managed by symlinked dotfiles.
    if [[ -L "$gitconfig" ]]; then

        warn "Git configuration is a symbolic link."
        warn "Update your dotfiles instead."

        return
    fi

    # Preserve the existing configuration before modifying it.
    if [[ -f "$gitconfig" ]]; then

        backup="$(mktemp "$gitconfig.bak.XXXXXX")"

        cp -- "$gitconfig" "$backup"

        msg "Backup created: $backup"
    fi

    git config --global --replace-all user.name "$GIT_NAME"
    git config --global --replace-all user.email "$GIT_EMAIL"

    msg "Git identity updated."
}

# -----------------------------------------------------------------------------
# Main
# -----------------------------------------------------------------------------

if [[ -f "$BACKUP_ARCHIVE" ]]; then
    restore_backup
else
    setup_smartcard
fi

# Check that the expected secret key is known to GPG.
if ! gpg --list-secret-keys "$FINGERPRINT" >/dev/null; then
    die "Expected GPG secret key not found."
fi

configure_ssh
configure_git

# -----------------------------------------------------------------------------
# Final instructions
# -----------------------------------------------------------------------------

msg "Available GPG secret keys:"

gpg --list-secret-keys "$FINGERPRINT"

if [[ "$SSH_ENABLED" == true ]]; then

    msg "To test your GitHub SSH connection:"

    printf '  ssh -T git@github.com\n'
fi

msg "GPG setup completed."

printf '\nOpen a new terminal if you need to refresh your shell environment.\n'
