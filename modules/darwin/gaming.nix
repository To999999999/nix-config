{ config, lib, ... }:

let
  tapName = "local/versions";
  brew = "${config.homebrew.prefix}/bin/brew";
  brewUser = config.homebrew.user;
in
{
  homebrew = {
    enable = true;

    taps = [
      {
        name = tapName;
        trusted = true;
      }
    ];

    casks = [
      "steam"
      "nvidia-geforce-now"
      "dolphin"

      # Pinned CrossOver version
      {
        name = "local/versions/crossover@26.2";
        greedy = false;
      }
    ];
  };

  # Install the custom Homebrew tap before brew bundle runs.

  system.activationScripts.preActivation.text = ''
    set -eu

    brew="${brew}"
    brew_user=${lib.escapeShellArg brewUser}
    tap_name="${tapName}"

    if [ ! -x "$brew" ]; then
      echo "Homebrew not found: $brew" >&2
      exit 1
    fi

    # Create the tap only if it doesn't exist.
    if ! /usr/bin/sudo -H -u "$brew_user" "$brew" tap | /usr/bin/grep -Fxq "$tap_name"; then
      /usr/bin/sudo -H -u "$brew_user" /usr/bin/env HOMEBREW_NO_AUTO_UPDATE=1 "$brew" tap-new "$tap_name"
    fi

    # Locate the tap.
    tap_dir=$(/usr/bin/sudo -H -u "$brew_user" "$brew" --repository "$tap_name")

    # Source and destination.
    cask_source="${./casks}/crossover@26.2.rb"
    cask_target="$tap_dir/Casks/crossover@26.2.rb"

    echo "CrossOver cask source: $cask_source"
    echo "CrossOver cask target: $cask_target"

    if [ ! -f "$cask_source" ]; then
      echo "CrossOver cask source file not found" >&2
      exit 1
    fi

    # Copy the cask into the local tap.
    /usr/bin/sudo -H -u "$brew_user" /bin/mkdir -p "$tap_dir/Casks"
    /usr/bin/sudo -H -u "$brew_user" /usr/bin/install -m 0644 "$cask_source" "$cask_target"

    echo "CrossOver 26.2 cask installed into local tap"
  '';
}

