{ config, pkgs, lib, username, hostOS, ... }:

let
  isDarwin = hostOS == "darwin";
  isNixOS = hostOS == "nixos";

  userHome =
    if isDarwin then "/Users/${username}"
    else if isNixOS then config.users.users.${username}.home
    else throw "Unsupported operating system: ${hostOS}";

  passwordStoreRepo = "git@github.com:To999999999/password-store.git";

  # ---------------------------------------------------------------------------
  # Brave detection
  # ---------------------------------------------------------------------------

  braveCheck =
    if isDarwin then ''
      [ -d "/Applications/Brave Browser.app" ] ||
        [ -d "$HOME/Applications/Brave Browser.app" ] ||
        command -v brave >/dev/null 2>&1
    '' else if isNixOS then ''
      command -v brave >/dev/null 2>&1 ||
        command -v brave-browser >/dev/null 2>&1
    '' else throw "Unsupported operating system: ${hostOS}";

  # ---------------------------------------------------------------------------
  # Shared setup script
  # ---------------------------------------------------------------------------

  setupPass = pkgs.writeShellScriptBin "setup-pass" ''
    set -eu
    umask 077

    export HOME=${lib.escapeShellArg userHome}
    export USER=${lib.escapeShellArg username}
    export LOGNAME=${lib.escapeShellArg username}
    export PASSWORD_STORE_DIR="$HOME/.password-store"

    export PATH="${
      lib.makeBinPath [
        pkgs.git
        pkgs.openssh
        pkgs.gnupg
        pkgs.coreutils
      ]
    }:/run/current-system/sw/bin:/usr/bin:/bin:/usr/sbin:/sbin''${PATH:+:$PATH}"

    if [ "$(id -un)" != ${lib.escapeShellArg username} ]; then
      echo "Run setup-pass as ${username}, without sudo." >&2
      exit 1
    fi

    # -------------------------------------------------------------------------
    # Password store
    # -------------------------------------------------------------------------

    if [ ! -d "$PASSWORD_STORE_DIR/.git" ]; then
      if [ -e "$PASSWORD_STORE_DIR" ] || [ -L "$PASSWORD_STORE_DIR" ]; then
        echo "Refusing to clone: $PASSWORD_STORE_DIR already exists." >&2
        exit 1
      fi

      # Use the GPG SSH agent if no SSH agent is already available.
      if [ ! -S "''${SSH_AUTH_SOCK:-}" ]; then
        gpg_socket="$(gpgconf --list-dirs agent-ssh-socket 2>/dev/null || true)"

        if [ -S "$gpg_socket" ]; then
          export SSH_AUTH_SOCK="$gpg_socket"
        fi
      fi

      echo "Cloning password store..." >&2

      if [ "''${1:-}" = "--automatic" ]; then
        GIT_TERMINAL_PROMPT=0 \
          GIT_SSH_COMMAND="ssh -o BatchMode=yes -o StrictHostKeyChecking=yes -o ConnectTimeout=5" \
          timeout --kill-after=5s 30s \
          git clone \
            ${lib.escapeShellArg passwordStoreRepo} \
            "$PASSWORD_STORE_DIR"
      else
        git clone \
          ${lib.escapeShellArg passwordStoreRepo} \
          "$PASSWORD_STORE_DIR"
      fi
    else
      echo "Password store already exists." >&2
    fi

    # -------------------------------------------------------------------------
    # Browserpass
    # -------------------------------------------------------------------------

    brave_available() {
      ${braveCheck}
    }

    if ! brave_available; then
      echo "Brave is not installed; skipping Browserpass." >&2
      exit 0
    fi

    ${if isDarwin then ''
      manifest="$HOME/Library/Application Support/BraveSoftware/Brave-Browser/NativeMessagingHosts/com.github.browserpass.native.json"
    '' else ''
      export XDG_CONFIG_HOME="''${XDG_CONFIG_HOME:-$HOME/.config}"

      manifest="$XDG_CONFIG_HOME/BraveSoftware/Brave-Browser/NativeMessagingHosts/com.github.browserpass.native.json"
    ''}

    echo "Registering Browserpass native messaging host..." >&2

    ${pkgs.gnumake}/bin/make \
      --no-print-directory \
      PREFIX="${pkgs.browserpass}" \
      -f "${pkgs.browserpass}/lib/browserpass/Makefile" \
      hosts-brave-user

    if [ ! -e "$manifest" ]; then
      echo "Browserpass manifest was not created: $manifest" >&2
      exit 1
    fi

    host_path="$(
      ${pkgs.jq}/bin/jq -er '.path' "$manifest"
    )"

    if [ ! -x "$host_path" ]; then
      echo "Browserpass native host is not executable: $host_path" >&2
      exit 1
    fi

    echo "Browserpass native host registered successfully." >&2
    "$host_path" --version >&2
  '';

in
{
  config = lib.mkMerge [
    # -------------------------------------------------------------------------
    # Common packages
    # -------------------------------------------------------------------------

    {
      environment.systemPackages = [
        pkgs.pass
        pkgs.gnupg
        setupPass
      ];
    }

    # -------------------------------------------------------------------------
    # macOS activation
    # -------------------------------------------------------------------------

    (if isDarwin then {
      system.activationScripts.postActivation.text = lib.mkOrder 1600 ''
        if ! /usr/bin/sudo \
          -H \
          -u ${lib.escapeShellArg username} \
          ${setupPass}/bin/setup-pass --automatic
        then
          echo "Pass setup incomplete. Run setup-pass manually later." >&2
        fi
      '';

    # -------------------------------------------------------------------------
    # NixOS activation
    # -------------------------------------------------------------------------

    } else if isNixOS then {
      systemd.services.pass-bootstrap = {
        description = "Password store bootstrap";

        wantedBy = [ "multi-user.target" ];

        wants = [ "network-online.target" ];

        after = [
          "network-online.target"
          "dotfiles-bootstrap.service"
        ];

        serviceConfig = {
          Type = "oneshot";
          User = username;
        };

        script = ''
          if ! ${setupPass}/bin/setup-pass --automatic; then
            echo "Pass setup incomplete. Run setup-pass manually later." >&2
          fi
        '';
      };

    } else
      throw "Unsupported operating system: ${hostOS}")
  ];
}
