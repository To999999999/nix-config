{ pkgs, ... }:

let
  # Python runtime used by Neovim plugins and Python-based tooling.
  python = pkgs.python3.withPackages (pythonPackages: with pythonPackages; [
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
    clang-tools # Includes clangd
    cmake
    gnumake
    pkg-config

    # Archive utilities
    unzip

    # Search utilities
    ripgrep
    fd

    # JavaScript / TypeScript plugin ecosystem
    nodejs # Includes npm

    # Rust plugin and native-extension builds
    cargo
    rustc

    # Python plugin ecosystem
    python

    # Common dependencies used by Neovim plugins
    git
    curl
    wget
    jq

    # Tree-sitter parser support
    tree-sitter

    # Lua tooling
    lua
    luarocks

    # Nix
    nil
    nixfmt
  ];
}
