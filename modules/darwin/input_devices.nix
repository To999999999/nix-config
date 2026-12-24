{ config, lib, ... }:

let
  user = config.system.primaryUser;
  home = "/Users/${user}";
in
{
  system.keyboard = {
    enableKeyMapping = true;
  };

  system.defaults = {
    NSGlobalDomain = {
      # Trackpad speed.
      "com.apple.trackpad.scaling" = 2.0;

      # Keyboard repeat.
      InitialKeyRepeat = 15;
      KeyRepeat = 2;

      AppleKeyboardUIMode = 0;

      NSAutomaticSpellingCorrectionEnabled = false;
      NSAutomaticCapitalizationEnabled = false;
      NSAutomaticPeriodSubstitutionEnabled = false;
      NSAutomaticDashSubstitutionEnabled = false;
      NSAutomaticQuoteSubstitutionEnabled = false;
      NSAutomaticInlinePredictionEnabled = false;

      # Holding "e" repeats the letter instead of showing accents.
      ApplePressAndHoldEnabled = false;
    };

    CustomUserPreferences = {
      "com.apple.symbolichotkeys" = {
        AppleSymbolicHotKeys = {
          # Disable ⌘ Space (Show Spotlight Search).
          "64" = {
            enabled = false;
          };

          # Disable ⌘⌥ Space (Show Finder Search Window).
          "65" = {
            enabled = false;
          };
        };
      };
    };
  };

  system.activationScripts.postActivation.text = lib.mkAfter ''
    /usr/bin/sudo \
      -u ${lib.escapeShellArg user} \
      /bin/sh -c ${lib.escapeShellArg ''
        export HOME=${lib.escapeShellArg home}

        # Mouse speed.
        /usr/bin/defaults write NSGlobalDomain com.apple.mouse.scaling -float 3.0

        # Keyboard brightness.
        /usr/bin/defaults write com.apple.BezelServices kDim -bool true
        /usr/bin/defaults write com.apple.BezelServices kDimLevel -int 25
        /usr/bin/defaults write com.apple.BezelServices kDimTime -int 0

        # Globe/Fn key → Emoji & Symbols.
        /usr/bin/defaults write com.apple.HIToolbox AppleFnUsageType -int 2

        # Input menu.
        /usr/bin/defaults write com.apple.TextInputMenu visible -bool true

        # Spelling automatic by language.
        /usr/bin/defaults write NSGlobalDomain NSSpellCheckerAutomaticallyIdentifiesLanguages -bool true

        # Straight quotes.
        /usr/bin/defaults write NSGlobalDomain NSDoubleQuoteSubstitutionEnabled -bool false
        /usr/bin/defaults write NSGlobalDomain NSSingleQuoteSubstitutionEnabled -bool false

        # Also write this via defaults because it can be stubborn.
        /usr/bin/defaults write NSGlobalDomain ApplePressAndHoldEnabled -bool false

        # Hide Spotlight from the menu bar.
        /usr/bin/defaults -currentHost write com.apple.Spotlight MenuItemHidden -int 1

        # Restart preferences daemon.
        /usr/bin/killall cfprefsd 2>/dev/null || true

        # Refresh the menu bar.
        /usr/bin/killall SystemUIServer >/dev/null 2>&1 || true
      ''}
  '';
}
