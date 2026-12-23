{ inputs, ... }:

{
  imports = [
    inputs.nix-homebrew.darwinModules.nix-homebrew
    inputs.sops-nix.darwinModules.sops
    ./modules/packages.nix
    ./modules/dock.nix
    ./modules/homebrew.nix
    ./modules/zsh.nix
    ./modules/gpg.nix
    ./modules/wireguard_mbp.nix
    ./modules/security.nix
    ./modules/finder.nix
    ./modules/input_devices.nix
    ./modules/dotfiles.nix
    ./modules/pass.nix
    ./modules/misc.nix
    ./modules/neovim.nix
    ./modules/gaming.nix
  ];

  system.primaryUser = "adrien";

  # To make those nix installation settings permanent on this machine
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  # System-wide SOPS identity.
  sops.age = {
    keyFile = "/etc/sops/age.key";
    sshKeyPaths = [ ];
  };
  
  # Can check the version by doing darwin-version (uses the Git revision)
  system.configurationRevision = inputs.self.rev or inputs.self.dirtyRev or null;

  # Backwards compatibility; do not casually change
  system.stateVersion = 6;

  nixpkgs.hostPlatform = "aarch64-darwin";
}
