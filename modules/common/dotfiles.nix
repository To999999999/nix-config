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

    echo "Running dotfiles bootstrap..." >&2

    # Install dotfiles only on a fresh setup.
    if [ ! -d "$HOME/dotfiles" ]; then
      echo "Cloning dotfiles..." >&2

      git clone \
        https://github.com/To999999999/dotfiles.git \
        "$HOME/dotfiles"

      cd "$HOME/dotfiles"
      ./pdot.sh

      # Refresh GPG configuration if GPG is available.
      if command -v gpgconf >/dev/null 2>&1; then
        ${if isDarwin then ''
          gpgconf --kill gpg-agent
          gpgconf --launch gpg-agent
        '' else if isNixOS then ''
          gpgconf --reload gpg-agent
        '' else throw "Unsupported operating system: ${hostOS}"}
      fi
    else
      echo "Dotfiles already exist; skipping." >&2
    fi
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
