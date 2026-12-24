{ pkgs, ... }:

let
  # Python runtime used by Neovim plugins and Python-based tooling.
  pythonEnv = pkgs.python3.withPackages (ps: with ps; [
    pip
    pynvim
    virtualenv
  ]);
in
{
  environment.systemPackages = with pkgs; [
    # Editor
    neovim

    # General build tools
    clang
    clang-tools
    cmake
    gnumake
    pkg-config

    # Archive utilities
    unzip

    # Search utilities
    ripgrep
    fd

    # JavaScript / TypeScript
    nodejs

    # Rust
    cargo
    rustc

    # Python
    pythonEnv

    # Common plugin dependencies
    git
    curl
    wget
    jq

    # Tree-sitter
    tree-sitter

    # Lua
    lua
    luarocks

    # Nix
    nil
    nixfmt
  ];
}
