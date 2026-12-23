{ config, pkgs, lib, ... }:

let
  user = config.system.primaryUser;
  home = "/Users/${user}";

  # Standard Homebrew prefixes.
  brewPrefix =
    if pkgs.stdenv.hostPlatform.isAarch64
    then "/opt/homebrew"
    else "/usr/local";

  pinentryTouchId =
    "${brewPrefix}/opt/pinentry-touchid/bin/pinentry-touchid";
in
{
  # ---------------------------------------------------------------------------
  # Packages
  # ---------------------------------------------------------------------------

  environment.systemPackages = [
    pkgs.gnupg
  ];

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

  # ---------------------------------------------------------------------------
  # GPG agent
  # ---------------------------------------------------------------------------

  # GPG starts its agent automatically when needed, but SSH cannot.
  # Ensure the agent is available when opening a terminal.
  programs.zsh.interactiveShellInit = ''
    ${pkgs.gnupg}/bin/gpgconf --launch gpg-agent
  '';

  # ---------------------------------------------------------------------------
  # GPG configuration and key bootstrap
  # ---------------------------------------------------------------------------

  system.activationScripts.postActivation.text = lib.mkAfter ''
    /usr/bin/sudo \
      -u ${lib.escapeShellArg user} \
      /bin/sh -c ${lib.escapeShellArg ''
        set -eu

        # User environment.
        export HOME=${lib.escapeShellArg home}
        export USER=${lib.escapeShellArg user}
        export LOGNAME=${lib.escapeShellArg user}
        export GNUPGHOME="$HOME/.gnupg"

        echo "Running GPG bootstrap..." >&2

        # Prepare the GPG directory.
        /bin/mkdir -p "$GNUPGHOME"
        /bin/chmod 700 "$GNUPGHOME"

        # Check that pinentry-touchid is installed.
        if [ ! -x ${lib.escapeShellArg pinentryTouchId} ]; then
          echo "Warning: pinentry-touchid is not installed at:" >&2
          echo "  ${pinentryTouchId}" >&2
          echo "Homebrew may not have completed installation yet." >&2
        fi

        # Check whether GPG private keys already exist.
        secret_key_found=false

        if [ -d "$GNUPGHOME/private-keys-v1.d" ]; then
          if /usr/bin/find \
            "$GNUPGHOME/private-keys-v1.d" \
            -type f \
            -name "*.key" \
            -print \
            -quit \
            2>/dev/null |
            /usr/bin/grep -q .
          then
            secret_key_found=true
          fi
        fi

        # Bootstrap GPG keys only when no private keys exist.
        if [ "$secret_key_found" = false ]; then
          echo "No GPG secret keys found; bootstrapping..." >&2

          setup_script="$HOME/setup-gpg-keys.sh"

          cleanup_setup_script() {
            /bin/rm -f "$setup_script"
          }

          trap cleanup_setup_script EXIT

          ${pkgs.curl}/bin/curl \
            --fail \
            --silent \
            --show-error \
            --location \
            --output "$setup_script" \
            https://raw.githubusercontent.com/To999999999/keys/main/setup.sh

          /bin/chmod 700 "$setup_script"

          /bin/sh "$setup_script"

          cleanup_setup_script
          trap - EXIT
        else
          echo "GPG private keys already exist; skipping bootstrap." >&2
        fi

        # Pinentry Keychain preferences.
        /usr/bin/defaults \
          write \
          org.gpgtools.common \
          DisableKeychain \
          -bool false

        /usr/bin/defaults \
          write \
          org.gpgtools.pinentry-mac \
          DisableKeychain \
          -bool false

        # Refresh macOS preferences.
        /usr/bin/killall \
          cfprefsd \
          2>/dev/null \
          || true

        # Ensure the GPG agent is running after activation.
        ${pkgs.gnupg}/bin/gpgconf --launch gpg-agent
      ''}
  '';
}
