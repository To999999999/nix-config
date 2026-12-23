{ pkgs, ... }:

{
  programs.zsh.interactiveShellInit = ''
    source ${pkgs.antidote}/share/antidote/antidote.zsh
    antidote load
  '';
}
