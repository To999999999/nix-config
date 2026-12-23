{ config, pkgs, lib, ... }:

let
  username = config.system.primaryUser;
  homeDirectory = "/Users/${username}";
in
{
  # ---------------------------------------------------------------------------
  # Dotfiles bootstrap
  # ---------------------------------------------------------------------------

  system.activationScripts.postActivation.text = lib.mkAfter ''
    /usr/bin/sudo \
      -u ${lib.escapeShellArg username} \
      /bin/sh -c ${lib.escapeShellArg ''
        export HOME=${lib.escapeShellArg homeDirectory}
        export PATH="${pkgs.git}/bin:${pkgs.gnupg}/bin:/usr/bin:/bin:/usr/sbin:/sbin"

        echo "Running dotfiles bootstrap..." >&2

        # Install dotfiles only on a fresh setup.
        if [ ! -d "$HOME/dotfiles" ]; then
          echo "Cloning dotfiles..." >&2

          cd "$HOME"

          git clone \
            https://github.com/To999999999/dotfiles.git \
            "$HOME/dotfiles"

          cd "$HOME/dotfiles"
          ./pdot.sh

          # Restart GPG to load any newly installed configuration.
          gpgconf --kill gpg-agent
          gpgconf --launch gpg-agent
        else
          echo "Dotfiles already exist; skipping." >&2
        fi
      ''}
  '';
}
