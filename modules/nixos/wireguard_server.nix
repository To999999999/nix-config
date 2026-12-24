{ config, lib, ... }:

let
  # ---------------------------------------------------------------------------
  # Server configuration
  # ---------------------------------------------------------------------------

  wireguard = {
    interface = "wg0";
    externalInterface = "end0";
    port = 51820;

    addresses = [
      "10.7.0.1/24"
      "fd42:42:42::1/64"
    ];
  };

  secretsFile = ../../secrets/wireguard_server.yaml;

  # ---------------------------------------------------------------------------
  # Clients
  # ---------------------------------------------------------------------------

  clients = [
    {
      name = "client1";
      publicKey = "elA8jwYRqgOp6nUwL6RoW6U9pfvBTHq7Nm+qfNUW700=";

      allowedIPs = [
        "10.7.0.2/32"
        "fd42:42:42::2/128"
      ];
    }

    {
      name = "client2";
      publicKey = "WNBUBFW6POJ7mfKdlGJ/ZiWPsSqVaD6kPtWZxeRj7Sg=";

      allowedIPs = [
        "10.7.0.3/32"
        "fd42:42:42::3/128"
      ];
    }

    {
      name = "client3";
      publicKey = "MihXzBNGYk0vy7jzMStXaQ9nM3j42Nc5aqql8pGXZTo=";

      allowedIPs = [
        "10.7.0.4/32"
        "fd42:42:42::4/128"
      ];
    }

    {
      name = "client4";
      publicKey = "uyu761xsvAB8kpBTrCmvxUjp8I4czb0xDNd/R5PdgW8=";

      allowedIPs = [
        "10.7.0.5/32"
        "fd42:42:42::5/128"
      ];
    }

    {
      name = "client5";
      publicKey = "0Cb1q52q+ow4rxu+iDaTyNlHf39kpwq4Zc8QC+s5VVo=";

      allowedIPs = [
        "10.7.0.6/32"
        "fd42:42:42::6/128"
      ];
    }
  ];

  # Server private key and automatically generated client PSK names.
  secretNames =
    [ "wg-server-private" ]
    ++ map (client: "wg-${client.name}-psk") clients;

in
{
  # ---------------------------------------------------------------------------
  # Routing
  # ---------------------------------------------------------------------------

  boot.kernel.sysctl = {
    "net.ipv4.ip_forward" = 1;
    "net.ipv6.conf.all.forwarding" = 1;
  };

  networking.nat = {
    enable = true;
    enableIPv6 = true;

    externalInterface = wireguard.externalInterface;

    internalInterfaces = [
      wireguard.interface
    ];
  };

  # ---------------------------------------------------------------------------
  # Firewall
  # ---------------------------------------------------------------------------

  networking.firewall.allowedUDPPorts = [
    wireguard.port
  ];

  # ---------------------------------------------------------------------------
  # Secrets
  # ---------------------------------------------------------------------------

  sops.secrets = lib.genAttrs secretNames (_: {
    sopsFile = secretsFile;
    owner = "root";
    mode = "0400";
  });

  # ---------------------------------------------------------------------------
  # WireGuard interface
  # ---------------------------------------------------------------------------

  networking.wireguard.interfaces.${wireguard.interface} = {
    ips = wireguard.addresses;

    listenPort = wireguard.port;

    privateKeyFile = config.sops.secrets.wg-server-private.path;

    peers = map (client: {
      inherit (client) publicKey allowedIPs;

      presharedKeyFile =
        config.sops.secrets."wg-${client.name}-psk".path;
    }) clients;
  };
}
