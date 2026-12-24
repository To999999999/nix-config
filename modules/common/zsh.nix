{ pkgs, ... }:

{
  programs.zsh = {
    enable = true;

    interactiveShellInit = ''
      source ${pkgs.antidote}/share/antidote/antidote.zsh
      antidote load
    '';
  };
}
