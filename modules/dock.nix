{ config, ... }:

{
  system.defaults.dock = {
    autohide = true;
    autohide-delay = 0.0;
    autohide-time-modifier = 0.0;
    tilesize = 60;

    static-only = false;
    persistent-apps = [];

    persistent-others = [
      "/Users/${config.system.primaryUser}/Downloads"
    ];

    show-recents = false;
    launchanim = false;
    mineffect = "scale";

    # Show minimized windows separately in the Dock
    minimize-to-application = false;

    mru-spaces = false;
    expose-group-apps = true;
    show-process-indicators = true;
  };
}
