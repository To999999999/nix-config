{ config, lib, ... }:

let
  user = config.system.primaryUser;
  home = "/Users/${user}";
in
{
  # Finder settings supported directly by nix-darwin.
  system.defaults.finder = {
    # Desktop volumes
    ShowHardDrivesOnDesktop = true;
    ShowExternalHardDrivesOnDesktop = true;
    ShowRemovableMediaOnDesktop = true;
    ShowMountedServersOnDesktop = true;

    # New Finder windows
    NewWindowTarget = "Other";
    NewWindowTargetPath = "file:///";

    # Search
    FXDefaultSearchScope = "SCcf";

    # Files
    AppleShowAllExtensions = true;
    AppleShowAllFiles = true;
    FXEnableExtensionChangeWarning = true;

    # Default to Icon View.
    FXPreferredViewStyle = "icnv";

    # Window components
    ShowPathbar = true;
    ShowStatusBar = true;

    # Keep directories before files.
    _FXSortFoldersFirst = true;
    _FXSortFoldersFirstOnDesktop = true;
  };

  system.defaults.CustomUserPreferences = {
    "com.apple.desktopservices" = {
      DSDontWriteNetworkStores = true;
      DSDontWriteUSBStores = true;
    };
  };

  # Finder stores sorting defaults inside nested preference dictionaries,
  # which nix-darwin does not currently expose as individual options.
  system.activationScripts.postActivation.text = lib.mkAfter ''
    /usr/bin/sudo \
      -u ${lib.escapeShellArg user} \
      /bin/sh -c ${lib.escapeShellArg ''
        set -eu

        export HOME=${lib.escapeShellArg home}

        defaults=/usr/bin/defaults
        plist_buddy=/usr/libexec/PlistBuddy

        # ---------------------------------------------------------------------
        # General Finder preferences
        # ---------------------------------------------------------------------

        "$defaults" write NSGlobalDomain \
          AppleWindowTabbingMode \
          -string manual

        "$defaults" write com.apple.finder \
          FinderSpawnTab \
          -bool false

        "$defaults" write com.apple.finder \
          AppleWindowTabbingMode \
          -string manual

        "$defaults" write com.apple.finder \
          WarnOnEmptyTrash \
          -bool true

        "$defaults" write com.apple.finder \
          FXEnableRemoveFromICloudDriveWarning \
          -bool true

        "$defaults" write com.apple.finder \
          ShowRecentTags \
          -bool false

        "$defaults" write com.apple.finder \
          FavoriteTagNames \
          -array

        "$defaults" write com.apple.finder \
          ShowSidebar \
          -bool true

        # ---------------------------------------------------------------------
        # Finder sidebar
        # ---------------------------------------------------------------------

        "$defaults" write com.apple.sidebarlists \
          systemitems \
          -dict-add ShowEjectables \
          -bool true

        "$defaults" write com.apple.sidebarlists \
          systemitems \
          -dict-add ShowHardDisks \
          -bool true

        "$defaults" write com.apple.sidebarlists \
          systemitems \
          -dict-add ShowRemovable \
          -bool true

        "$defaults" write com.apple.sidebarlists \
          systemitems \
          -dict-add ShowServers \
          -bool true

        # ---------------------------------------------------------------------
        # Grouping
        #
        # Sorting and grouping are separate in Finder. Disable grouping so
        # items appear in one continuous view sorted by Kind.
        # ---------------------------------------------------------------------

        for key in \
          FXArrangeGroupViewBy \
          FXDefaultGroupBy \
          FXPreferredGroupBy
        do
          "$defaults" write com.apple.finder \
            "$key" \
            -string None
        done

        # ---------------------------------------------------------------------
        # View templates
        #
        # Finder stores icon and list sorting inside nested dictionaries.
        # Export the preferences domain, update it, then import it again.
        # ---------------------------------------------------------------------

        finder_preferences="$(
          /usr/bin/mktemp \
            "$HOME/Library/Preferences/com.apple.finder.XXXXXX.plist"
        )"

        cleanup() {
          /bin/rm -f "$finder_preferences"
        }

        trap cleanup EXIT HUP INT TERM

        "$defaults" export \
          com.apple.finder \
          "$finder_preferences"

        plist_exists() {
          "$plist_buddy" \
            -c "Print $1" \
            "$finder_preferences" \
            >/dev/null 2>&1
        }

        set_string() {
          path="$1"
          value="$2"

          if plist_exists "$path"; then
            "$plist_buddy" \
              -c "Set $path $value" \
              "$finder_preferences"
          else
            "$plist_buddy" \
              -c "Add $path string $value" \
              "$finder_preferences"
          fi
        }

        configure_view_template() {
          template="$1"
          template_path=":$template"

          plist_exists "$template_path" || return 0

          # Icon View: Sort by Kind.
          if plist_exists "$template_path:IconViewSettings"; then
            set_string \
              "$template_path:IconViewSettings:arrangeBy" \
              kind
          fi

          # List View: Sort by Kind.
          if plist_exists "$template_path:ListViewSettings"; then
            set_string \
              "$template_path:ListViewSettings:sortColumn" \
              kind
          fi

          if plist_exists "$template_path:ExtendedListViewSettingsV2"; then
            set_string \
              "$template_path:ExtendedListViewSettingsV2:sortColumn" \
              kind
          fi
        }

        # Standard Finder windows.
        configure_view_template StandardViewSettings
        configure_view_template FK_StandardViewSettings

        # Special Finder locations.
        configure_view_template DesktopViewSettings
        configure_view_template TrashViewSettings

        "$defaults" import \
          com.apple.finder \
          "$finder_preferences"

        # Reload the user preference cache and Finder.
        /usr/bin/killall cfprefsd 2>/dev/null || true
        /usr/bin/killall Finder 2>/dev/null || true
      ''}
  '';
}
