{ config, lib, pkgs, ... }:

let
  primaryUser = config.system.primaryUser;

  wireguard = {
    interface = "wg0";
    dnsServer = "10.7.0.1";

    dnsStateDirectory = "/var/run/wireguard/wg0-dns";
    binDirectory = "/run/current-system/sw/bin";
  };

  folderSyncSource = pkgs.fetchurl {
    url = "https://raw.githubusercontent.com/To999999999/vpn_nas_etc/refs/heads/main/folder-sync.sh";

    hash = "sha256-cX4qC6HmMGj9YIb9E088CVWFmK+r1I7AF6cwkxGK/2Q=";
  };

  folderSync = pkgs.writeShellScriptBin "folder-sync" ''
    ${builtins.readFile folderSyncSource}
  '';
in
{
  # ---------------------------------------------------------------------------
  # Folder Sync
  # ---------------------------------------------------------------------------

  environment.systemPackages = [
    folderSync

    # Runtime dependencies used by folder-sync.
    pkgs.bash
    pkgs.coreutils
    pkgs.gawk
    pkgs.gnugrep
    pkgs.gnupg
    pkgs.openssh
    pkgs.rsync
    pkgs.util-linux
  ];

  # ---------------------------------------------------------------------------
  # Secrets
  # ---------------------------------------------------------------------------

  sops = {
    defaultSopsFile = ../../secrets/wireguard.yaml;

    secrets = {
      "wg-client-private" = {
        owner = "root";
        mode = "0400";
      };

      "wg-client-psk" = {
        owner = "root";
        mode = "0400";
      };

      "wg-server-endpoint" = {
        owner = "root";
        mode = "0400";
      };
    };

    templates."${wireguard.interface}.conf" = {
      content =
        config.environment.etc."wireguard/${wireguard.interface}.conf".text;

      owner = "root";
      mode = "0600";
    };
  };

  # Use the SOPS-rendered configuration instead of the static
  # configuration generated in the Nix store.
  environment.etc."wireguard/${wireguard.interface}.conf".source =
    lib.mkForce config.sops.templates."${wireguard.interface}.conf".path;

  # ---------------------------------------------------------------------------
  # WireGuard
  # ---------------------------------------------------------------------------

  networking.wg-quick.interfaces.${wireguard.interface} = {
    autostart = false;

    address = [
      "10.7.0.2/32"
      "fd42:42:42::2/64"
    ];

    # Do not let wg-quick manage DNS on macOS.
    #
    # mkForce also prevents another imported module from merging the old
    # 10.7.0.1 value back into the generated configuration.
    dns = lib.mkForce [ ];

    privateKeyFile =
      config.sops.secrets."wg-client-private".path;

    peers = [
      {
        publicKey =
          "auqb0WVA1Mba3/zw75AHjgBH+QwVwdrW5Kkbg2fSgD8=";

        presharedKeyFile =
          config.sops.secrets."wg-client-psk".path;

        endpoint =
          config.sops.placeholder."wg-server-endpoint";

        allowedIPs = [
          "0.0.0.0/0"
          "::/0"
        ];

        persistentKeepalive = 25;
      }
    ];

    # Save the current DNS configuration before connecting.
    preUp = ''
      set -eu

      state_directory=${lib.escapeShellArg wireguard.dnsStateDirectory}

      echo "Saving current DNS configuration"

      /bin/rm -rf "$state_directory"
      /bin/mkdir -p -m 700 "$state_directory"

      index=0

      /usr/sbin/networksetup -listallnetworkservices |
        /usr/bin/tail -n +2 |
        while IFS= read -r service; do
          # Disabled network services begin with an asterisk.
          case "$service" in
            \**)
              service="''${service#\*}"
              ;;
          esac

          [ -n "$service" ] || continue

          service_directory="$state_directory/$index"

          /bin/mkdir -p -m 700 "$service_directory"
          /usr/bin/printf '%s\n' "$service" \
            > "$service_directory/service"

          dns="$(
            /usr/sbin/networksetup \
              -getdnsservers \
              "$service"
          )"

          case "$dns" in
            "There aren't any DNS Servers set on "*)
              /usr/bin/printf '%s\n' Empty \
                > "$service_directory/dns"
              ;;

            *)
              /usr/bin/printf '%s\n' "$dns" \
                > "$service_directory/dns"
              ;;
          esac

          index=$((index + 1))
        done
    '';

    # Apply the VPN DNS after the tunnel is connected.
    postUp = ''
      set -eu

      state_directory=${lib.escapeShellArg wireguard.dnsStateDirectory}
      vpn_dns=${lib.escapeShellArg wireguard.dnsServer}

      echo "Applying WireGuard DNS: $vpn_dns"

      for service_directory in "$state_directory"/*; do
        [ -d "$service_directory" ] || continue

        service="$(
          /bin/cat "$service_directory/service"
        )"

        /usr/sbin/networksetup \
          -setdnsservers \
          "$service" \
          "$vpn_dns"
      done

      /usr/bin/dscacheutil -flushcache
      /usr/bin/killall -HUP mDNSResponder 2>/dev/null || true
    '';

    # Restore the exact DNS configuration saved by preUp.
    postDown = ''
      set -eu

      state_directory=${lib.escapeShellArg wireguard.dnsStateDirectory}

      echo "Restoring previous DNS configuration"

      restore_service_dns() {
        service="$1"
        dns_file="$2"

        if [ "$(/usr/bin/head -n 1 "$dns_file")" = Empty ]; then
          /usr/sbin/networksetup \
            -setdnsservers \
            "$service" \
            Empty

          return
        fi

        set --

        while IFS= read -r dns_server; do
          [ -n "$dns_server" ] || continue
          set -- "$@" "$dns_server"
        done < "$dns_file"

        if [ "$#" -gt 0 ]; then
          /usr/sbin/networksetup \
            -setdnsservers \
            "$service" \
            "$@"
        else
          /usr/sbin/networksetup \
            -setdnsservers \
            "$service" \
            Empty
        fi
      }

      if [ -d "$state_directory" ]; then
        for service_directory in "$state_directory"/*; do
          [ -d "$service_directory" ] || continue

          service="$(
            /bin/cat "$service_directory/service"
          )"

          restore_service_dns \
            "$service" \
            "$service_directory/dns"
        done

        /bin/rm -rf "$state_directory"
      fi

      /usr/bin/dscacheutil -flushcache
      /usr/bin/killall -HUP mDNSResponder 2>/dev/null || true
    '';
  };

  # ---------------------------------------------------------------------------
  # Passwordless WireGuard commands
  # ---------------------------------------------------------------------------

  security.sudo.extraConfig = ''
    ${primaryUser} ALL=(root) NOPASSWD: ${wireguard.binDirectory}/wg show
    ${primaryUser} ALL=(root) NOPASSWD: ${wireguard.binDirectory}/wg-quick up ${wireguard.interface}
    ${primaryUser} ALL=(root) NOPASSWD: ${wireguard.binDirectory}/wg-quick down ${wireguard.interface}

    ${primaryUser} ALL=(root) NOPASSWD: /sbin/mount_nfs -o vers=4\,resvport\,proto=tcp\,rw 10.7.0.1\:/Backup /Users/${primaryUser}/Backup
    ${primaryUser} ALL=(root) NOPASSWD: /sbin/umount /Users/${primaryUser}/Backup
  '';

  # ---------------------------------------------------------------------------
  # SwiftBar
  # ---------------------------------------------------------------------------

  homebrew = {
    enable = true;

    casks = [
      "swiftbar"
    ];
  };

  launchd.user.agents.swiftbar.serviceConfig = {
    ProgramArguments = [
      "/usr/bin/open"
      "-a"
      "SwiftBar"
    ];

    RunAtLoad = true;
  };
}
