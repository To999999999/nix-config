{ pkgs, hostOS, ... }:

let
  isDarwin = hostOS == "darwin";
  isNixOS = hostOS == "nixos";
in
{
  environment.systemPackages = with pkgs;

    # -------------------------------------------------------------------------
    # macOS packages
    # -------------------------------------------------------------------------

    if isDarwin then [
      neovim
      ghostty-bin
      git
      openssh
      gnupg
      antidote
      pass
      wireguard-tools
      sops
      age
      tmux
      sesh
      fd
      ffmpeg
      fzf
      ripgrep
      yazi
      zoxide
      tree
    ]

    # -------------------------------------------------------------------------
    # NixOS packages
    # -------------------------------------------------------------------------

    else if isNixOS then [
      neovim
      git
      openssh
      gnupg
      antidote
      pass
      wireguard-tools
      sops
      age
      tmux
      sesh
      fd
      ffmpeg
      fzf
      ripgrep
      yazi
      zoxide
      tree
    ]

    else throw "Unsupported operating system: ${hostOS}";

  # ---------------------------------------------------------------------------
  # Shared configuration
  # ---------------------------------------------------------------------------

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };
}
