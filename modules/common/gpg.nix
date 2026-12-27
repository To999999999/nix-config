{ config, pkgs, lib, username, hostOS, ... }:

let
  isDarwin = hostOS == "darwin";
  isNixOS = hostOS == "nixos";

  userHome =
    if isDarwin then "/Users/${username}"
    else if isNixOS then config.users.users.${username}.home
    else throw "Unsupported operating system: ${hostOS}";

  # Standard Homebrew prefixes.
  brewPrefix =
    if pkgs.stdenv.hostPlatform.isAarch64
    then "/opt/homebrew"
    else "/usr/local";

  pinentryTouchId =
    "${brewPrefix}/opt/pinentry-touchid/bin/pinentry-touchid";

  # ---------------------------------------------------------------------------
  # Shared user environment
  # ---------------------------------------------------------------------------

  userEnvironment = ''
    export HOME=${lib.escapeShellArg userHome}
    export USER=${lib.escapeShellArg username}
    export LOGNAME=${lib.escapeShellArg username}
    export GNUPGHOME="$HOME/.gnupg"
  '';

  # ---------------------------------------------------------------------------
  # GPG setup command
  # ---------------------------------------------------------------------------

  setupGpg = pkgs.writeShellScriptBin "setup-gpg" ''
    set -eu

    ${userEnvironment}

    export PATH="${
      lib.makeBinPath [
        pkgs.bash
        pkgs.gnupg
        pkgs.git
        pkgs.openssh
        pkgs.coreutils
        pkgs.gawk
        pkgs.gnugrep
        pkgs.gnutar
        pkgs.gzip
      ]
    }${lib.optionalString isDarwin ":${brewPrefix}/bin"}:/run/current-system/sw/bin:/usr/bin:/bin:/usr/sbin:/sbin"

    if [ "$(id -un)" != ${lib.escapeShellArg username} ]; then
      echo "Run setup-gpg as ${username}, without sudo." >&2
      exit 1
    fi

    export GPG_PUBLIC_KEY_FILE="${./gpg/public.asc}"
    export GPG_HOST_OS="${hostOS}"

    exec ${pkgs.bash}/bin/bash ${./gpg/setup.sh}
  '';

  # ---------------------------------------------------------------------------
  # macOS activation
  # ---------------------------------------------------------------------------

  darwinBootstrap = pkgs.writeShellScript "gpg-bootstrap" ''
    set -eu

    ${userEnvironment}

    echo "Running GPG bootstrap..." >&2

    /bin/mkdir -p "$GNUPGHOME"
    /bin/chmod 700 "$GNUPGHOME"

    # Check that pinentry-touchid is installed.
    if [ ! -x ${lib.escapeShellArg pinentryTouchId} ]; then
      echo "Warning: pinentry-touchid is not installed." >&2
      echo "Expected at ${pinentryTouchId}" >&2
    fi

    # Let pinentry-touchid handle Keychain integration.
    /usr/bin/defaults write \
      org.gpgtools.common DisableKeychain -bool true

    /usr/bin/defaults write \
      org.gpgtools.pinentry-mac DisableKeychain -bool true

    /usr/bin/killall cfprefsd 2>/dev/null || true

    # Check whether private keys or smartcard stubs already exist.
    private_keys="$GNUPGHOME/private-keys-v1.d"
    secret_key_found=false

    if [ -d "$private_keys" ]; then
      if [ -n "$(
        ${pkgs.findutils}/bin/find \
          "$private_keys" \
          -type f \
          -name "*.key" \
          -print \
          -quit
      )" ]; then
        secret_key_found=true
      fi
    fi

    # Bootstrap only when no private key files exist.
    if [ "$secret_key_found" = true ]; then
      echo "GPG private key files already exist; skipping bootstrap." >&2

    elif [ -t 0 ]; then
      echo "No GPG private keys found; bootstrapping..." >&2

      cd "$HOME"

      if ! ${setupGpg}/bin/setup-gpg; then
        echo "GPG setup incomplete. Run setup-gpg manually later." >&2
      fi

    else
      echo "No interactive terminal. Run setup-gpg manually later." >&2
    fi

    # Ensure the agent is running without restarting it unnecessarily.
    ${pkgs.gnupg}/bin/gpgconf --launch gpg-agent
  '';

in
{
  config = lib.mkMerge [

    # -------------------------------------------------------------------------
    # Common configuration
    # -------------------------------------------------------------------------

    {
      environment.systemPackages = [
        pkgs.gnupg
        setupGpg
      ];
    }

    # -------------------------------------------------------------------------
    # Operating-system-specific configuration
    # -------------------------------------------------------------------------

    (if isDarwin then {

      homebrew = {
        enable = true;

        taps = [
          "jorgelbg/tap"
        ];

        brews = [
          "pinentry-mac"
          "jorgelbg/tap/pinentry-touchid"
        ];
      };

      programs.zsh.interactiveShellInit = ''
        ${pkgs.gnupg}/bin/gpgconf --launch gpg-agent
      '';

      # Run after dotfiles, but before pass.
      system.activationScripts.postActivation.text = lib.mkOrder 1550 ''
        /usr/bin/sudo \
          -H \
          -u ${lib.escapeShellArg username} \
          ${darwinBootstrap}
      '';

    } else if isNixOS then {

      programs.gnupg.agent = {
        enable = true;
        enableSSHSupport = true;
        pinentryPackage = pkgs.pinentry-curses;
      };

      # Smartcard and YubiKey support.
      hardware.gpgSmartcards.enable = true;
      services.pcscd.enable = true;

    } else throw "Unsupported operating system: ${hostOS}")
  ];
}
