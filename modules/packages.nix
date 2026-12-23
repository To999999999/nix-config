{ pkgs, ... }:

{
  environment.systemPackages = with pkgs; [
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
  ];

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };

}
