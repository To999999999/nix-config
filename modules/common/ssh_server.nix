{ hostOS, ... }:

let
  isDarwin = hostOS == "darwin";
  isNixOS = hostOS == "nixos";
in
if isDarwin then {

  services.openssh = {
    enable = true;

    prependConfig = ''
      PasswordAuthentication no
      KbdInteractiveAuthentication no
      PermitRootLogin no
      PubkeyAuthentication yes
    '';
  };

} else if isNixOS then {

  services.openssh = {
    enable = true;

    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
      PubkeyAuthentication = true;
    };
  };

} else throw "Unsupported operating system: ${hostOS}"
