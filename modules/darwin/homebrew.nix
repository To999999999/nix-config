{ ... }:

{
  nix-homebrew = {
    enable = true;
    user = "adrien";
    enableRosetta = true;
  };

  homebrew = {
    enable = true;

    global = {
      autoUpdate = false;
    };

    onActivation = {
      autoUpdate = false;
      upgrade = true;
      cleanup = "none";
    };

    casks = [
      "brave-browser"
      "chatgpt"
      "swiftbar"
      "proton-mail-bridge"
      "raycast"
      "karabiner-elements"
      "downie"
      "vlc"
      "protonvpn"
      "proton-drive"
      "ollama-app"
      "audacity"
      "gimp"
      "utm"
      "yubico-authenticator"
      "balenaetcher"
      "signal"
      "docker-desktop"
      "thunderbird"
      "boosteroid"
    ];

    masApps = {
      "Xcode" = 497799835;
      "iMovie" = 408981434;
      "The Unarchiver" = 425424353;
    };
  };
}

