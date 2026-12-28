{ config, pkgs, lib, username, hostOS, ... }:

let
  isDarwin = hostOS == "darwin";
  isNixOS = hostOS == "nixos";

  homeDirectory =
    if isDarwin then "/Users/${username}"
    else if isNixOS then config.users.users.${username}.home
    else throw "Unsupported operating system: ${hostOS}";

  bootstrapPath = lib.makeBinPath (
    [ pkgs.git ] ++ config.environment.systemPackages
  );

  # ---------------------------------------------------------------------------
  # Shared dotfiles bootstrap
  # ---------------------------------------------------------------------------

  bootstrap = pkgs.writeShellScript "dotfiles-bootstrap" ''
    set -eu

    export HOME=${lib.escapeShellArg homeDirectory}
    export USER=${lib.escapeShellArg username}
    export LOGNAME=${lib.escapeShellArg username}

    export PATH="${bootstrapPath}:/usr/bin:/bin:/usr/sbin:/sbin"

    dotfiles_directory="$HOME/dotfiles"
    bootstrap_marker="$dotfiles_directory/.git/nix-bootstrap-complete"

    echo "Running dotfiles bootstrap..." >&2

    # Clone the repository if necessary.
    if [ ! -d "$dotfiles_directory/.git" ]; then
      if [ -e "$dotfiles_directory" ] || [ -L "$dotfiles_directory" ]; then
        echo "Dotfiles directory exists but is not a Git repository." >&2
        exit 1
      fi

      echo "Cloning dotfiles..." >&2

      git clone \
        https://github.com/To999999999/dotfiles.git \
        "$dotfiles_directory"
    fi

    # Skip installation if the bootstrap has already completed.
    if [ -f "$bootstrap_marker" ]; then
      echo "Dotfiles already installed; skipping." >&2
      exit 0
    fi

    # Install dotfiles without interactive confirmation.
    # Existing conflicting files are backed up by pdot.
    echo "Installing dotfiles..." >&2

    cd "$dotfiles_directory"

    ${pkgs.bash}/bin/bash ./pdot.sh -y

    # Record successful completion.
    touch "$bootstrap_marker"

    # Refresh GPG configuration if GPG is available.
    if command -v gpgconf >/dev/null 2>&1; then
      ${if isDarwin then ''
        gpgconf --kill gpg-agent || true

        gpgconf --launch gpg-agent ||
          echo "Warning: could not launch GPG agent." >&2
      '' else if isNixOS then ''
        gpgconf --reload gpg-agent ||
          echo "Warning: could not reload GPG agent." >&2
      '' else throw "Unsupported operating system: ${hostOS}"}
    fi

    echo "Dotfiles bootstrap completed." >&2
  '';

in

# -----------------------------------------------------------------------------
# macOS
# -----------------------------------------------------------------------------

if isDarwin then {
  system.activationScripts.postActivation.text = lib.mkAfter ''
    /usr/bin/sudo \
      -H \
      -u ${lib.escapeShellArg username} \
      ${bootstrap}
  '';

# -----------------------------------------------------------------------------
# NixOS
# -----------------------------------------------------------------------------

} else if isNixOS then {
  systemd.services.dotfiles-bootstrap = {
    description = "Dotfiles bootstrap";

    wantedBy = [ "multi-user.target" ];
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];

    serviceConfig = {
      Type = "oneshot";
      User = username;
      ExecStart = "${bootstrap}";
    };
  };

} else
  throw "Unsupported operating system: ${hostOS}"
