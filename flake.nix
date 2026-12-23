{
  description = "MacbookPro";

  inputs = {
    
    # The packages
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

    # The darwin specifics (configuration etc)
    nix-darwin.url = "github:nix-darwin/nix-darwin/master";
    nix-darwin.inputs.nixpkgs.follows = "nixpkgs"; # Uses the same revision repo as mine (nixpkgs-unstable) instead of whatever default

    # Homebrew source code(so i use the most recent version of homebrew)
    brew-src = {
      url = "github:Homebrew/brew";
      flake = false; # Cause its a source file not a flake, so it treats it like so
    };
    # Manages homebrew via nix
    nix-homebrew = {
      url = "github:zhaofengli/nix-homebrew";
      inputs.brew-src.follows = "brew-src";
    };

    # To manage homebrew
    # nix-homebrew.url = "github:zhaofengli/nix-homebrew";

    # For managing secrets (encryption)
    sops-nix.url = "github:Mic92/sops-nix";
    sops-nix.inputs.nixpkgs.follows = "nixpkgs";

    # Self made to open mails in the browser from aerc
    mail-html-open.url = "github:To999999999/mail-html-open";
  };

  outputs = inputs : {
    darwinConfigurations.mbp = inputs.nix-darwin.lib.darwinSystem {
      # Declares the arguments that can be used inside my modules
      specialArgs = {
        inherit inputs; #Means inputs = inputs
      };

      modules = [
        ./mbp.nix
      ];
    };
  };
}
