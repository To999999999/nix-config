{ inputs, pkgs, ... }:

let
  username = "pi";
in
{
  imports = [
    ./hardware/pi.nix

    # External module
    inputs.sops-nix.nixosModules.sops

    # Common modules
    ../modules/darwin/packages.nix
    ../modules/common/zsh.nix
    ../modules/common/ssh_server.nix
    ../modules/common/ssh.nix
    ../modules/common/dotfiles.nix
    ../modules/common/gpg.nix
    ../modules/common/pass.nix
    ../modules/common/neovim.nix

    # NixOS-specific modules
    ../modules/nixos/storage.nix
    ../modules/nixos/fan.nix
    ../modules/nixos/users.nix
    ../modules/nixos/wireguard_server.nix
    ../modules/nixos/nfs.nix
    ../modules/nixos/adguard.nix
  ];

  # ---------------------------------------------------------------------------
  # Host identity
  # ---------------------------------------------------------------------------

  _module.args = {
    inherit username;
  };

  nixpkgs.hostPlatform = "aarch64-linux";

  # ---------------------------------------------------------------------------
  # Boot loader
  # ---------------------------------------------------------------------------

  boot.loader = {
    grub.enable = false;
    generic-extlinux-compatible.enable = true;
  };

  # ---------------------------------------------------------------------------
  # Networking
  # ---------------------------------------------------------------------------

  networking = {
    hostName = "pi";
    networkmanager.enable = true;
  };

  # ---------------------------------------------------------------------------
  # Localisation
  # ---------------------------------------------------------------------------

  time.timeZone = "Europe/Paris";
  i18n.defaultLocale = "en_US.UTF-8";

  # ---------------------------------------------------------------------------
  # Packages
  # ---------------------------------------------------------------------------

  environment.systemPackages = with pkgs; [
    git
    neovim
    stow
    fd
    ripgrep
    gcc
    gnumake
    tree-sitter
  ];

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
  # Available through nixos-version --configuration-revision.
  system.configurationRevision =
    inputs.self.rev or inputs.self.dirtyRev or null;

  # Backwards compatibility; do not casually change.
  system.stateVersion = "26.11";
}
