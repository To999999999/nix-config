{ config, pkgs, lib, ... }:

let
  username = config.system.primaryUser;
  userHome = "/Users/${username}";

  passwordStoreRepo = "git@github.com:To999999999/password-store.git";

  userScript = pkgs.writeShellScript "configure-pass-browserpass" ''
    set -eu

    export HOME=${lib.escapeShellArg userHome}
    export USER=${lib.escapeShellArg username}
    export LOGNAME=${lib.escapeShellArg username}
    export PASSWORD_STORE_DIR="$HOME/.password-store"

    export PATH="${
      lib.makeBinPath [
        pkgs.git
        pkgs.openssh
        pkgs.gnumake
        pkgs.pass
        pkgs.browserpass
        pkgs.gnupg
        pkgs.pinentry_mac
      ]
    }:/usr/bin:/bin:/usr/sbin:/sbin"

    if [ ! -d "$PASSWORD_STORE_DIR/.git" ]; then
      if [ -e "$PASSWORD_STORE_DIR" ]; then
        echo "Refusing to clone: $PASSWORD_STORE_DIR exists but is not a Git repository." >&2
        exit 1
      fi

      echo "Cloning password store..." >&2

      ${pkgs.git}/bin/git clone \
        ${lib.escapeShellArg passwordStoreRepo} \
        "$PASSWORD_STORE_DIR"
    else
      echo "Password store already exists." >&2
    fi

    echo "Registering Browserpass native messaging host for Brave..." >&2

    ${pkgs.gnumake}/bin/make \
      --no-print-directory \
      PREFIX=${lib.escapeShellArg "${pkgs.browserpass}"} \
      -f ${lib.escapeShellArg "${pkgs.browserpass}/lib/browserpass/Makefile"} \
      hosts-brave-user

    manifest="$HOME/Library/Application Support/BraveSoftware/Brave-Browser/NativeMessagingHosts/com.github.browserpass.native.json"

    if [ ! -e "$manifest" ]; then
      echo "Browserpass manifest was not created: $manifest" >&2
      exit 1
    fi

    host_path="$(
      ${pkgs.python3}/bin/python3 -c '
import json
import sys

with open(sys.argv[1], encoding="utf-8") as f:
    manifest = json.load(f)

print(manifest["path"])
' "$manifest"
    )"

    if [ ! -x "$host_path" ]; then
      echo "Browserpass native host is not executable: $host_path" >&2
      exit 1
    fi

    echo "Browserpass native host registered successfully." >&2
    "$host_path" --version >&2
  '';
in
{
  environment.systemPackages = with pkgs; [
    pass
    browserpass
    gnupg
    pinentry_mac
  ];

  system.activationScripts.postActivation.text = lib.mkAfter ''
    echo "Configuring pass and Browserpass for ${username}..." >&2

    /usr/bin/sudo \
      -H \
      -u ${lib.escapeShellArg username} \
      ${userScript}
  '';
}
