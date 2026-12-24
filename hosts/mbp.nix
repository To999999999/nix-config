{ inputs, ... }:

let
  username = "adrien";
in
{
  imports = [
    # External modules
    inputs.nix-homebrew.darwinModules.nix-homebrew
    inputs.sops-nix.darwinModules.sops

    # Common modules
    ../modules/common/packages.nix
    ../modules/common/zsh.nix
    ../modules/common/ssh.nix
    ../modules/common/dotfiles.nix
    ../modules/common/gpg.nix
    ../modules/common/pass.nix
    ../modules/common/neovim.nix

    # Darwin-specific modules
    ../modules/darwin/dock.nix
    ../modules/darwin/homebrew.nix
    ../modules/darwin/wireguard_mbp.nix
    ../modules/darwin/security.nix
    ../modules/darwin/finder.nix
    ../modules/darwin/input_devices.nix
    ../modules/darwin/misc.nix
    ../modules/darwin/gaming.nix
  ];

  # ---------------------------------------------------------------------------
  # Host identity
  # ---------------------------------------------------------------------------

  _module.args = {
    inherit username;
  };

  system.primaryUser = username;

  nixpkgs.hostPlatform = "aarch64-darwin";

  # ---------------------------------------------------------------------------
  # Nix settings
  # ---------------------------------------------------------------------------

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  # ---------------------------------------------------------------------------
  # System-wide SOPS identity
  # ---------------------------------------------------------------------------

  sops.age = {
    keyFile = "/etc/sops/age.key";
    sshKeyPaths = [ ];
  };

  # ---------------------------------------------------------------------------
  # System version
  # ---------------------------------------------------------------------------

  # Git revision of this configuration.
  # Available through darwin-version.
  system.configurationRevision =
    inputs.self.rev or inputs.self.dirtyRev or null;

  # Backwards compatibility; do not casually change.
  system.stateVersion = 6;
}
