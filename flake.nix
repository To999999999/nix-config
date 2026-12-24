{
  description = "Declarative multi-host system configurations";

  inputs = {
    
    # The packages
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    nixpkgs-nixos.url = "github:NixOS/nixpkgs/nixos-unstable";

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

    # For managing secrets (encryption)
    sops-nix.url = "github:Mic92/sops-nix";
    sops-nix.inputs.nixpkgs.follows = "nixpkgs";

    # For managing the fan (on the raspberry pi)
    fan-controller = {
      url = "github:To999999999/fan-controller";
      inputs.nixpkgs.follows = "nixpkgs-nixos";
    };
  };

  outputs = inputs : {
    darwinConfigurations.mbp = inputs.nix-darwin.lib.darwinSystem {
      # Declares the arguments that can be used inside my modules
      specialArgs = {
        inherit inputs; #Means inputs = inputs
        hostOS = "darwin";
      };

      modules = [
        ./hosts/mbp.nix
      ];
    };

    nixosConfigurations.pi = inputs.nixpkgs-nixos.lib.nixosSystem {
      specialArgs = {
        inherit inputs;
        hostOS = "nixos";
      };

      modules = [
        ./hosts/pi.nix
      ];
    };
  };
}
