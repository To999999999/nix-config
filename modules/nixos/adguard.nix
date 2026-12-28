{ ... }:

let
  # WireGuard server addresses.
  serverIPv4 = "10.7.0.1";
  serverIPv6 = "fd42:42:42::1";

  # Service ports.
  webPort = 80;
  dnsPort = 53;

  # Query logs and statistics retention (90 days).
  retention = "2160h";

  # Generate a client from its name and WireGuard address.
  mkClient = name: id: {
    inherit name;

    ids = [
      "10.7.0.${toString id}"
      "fd42:42:42::${toString id}"
    ];

    use_global_settings = true;
  };
in
{
  # ---------------------------------------------------------------------------
  # AdGuard Home
  # ---------------------------------------------------------------------------

  services.adguardhome = {
    enable = true;
    mutableSettings = false;

    settings = {
      
      # Web interface.
      http.address = "${serverIPv4}:${toString webPort}";

      # No web interface authentication.
      users = [ ];

      # -----------------------------------------------------------------------
      # DNS
      # -----------------------------------------------------------------------

      dns = {
        bind_hosts = [
          serverIPv4
          serverIPv6
        ];

        port = dnsPort;

        upstream_dns = [
          "https://dns.digitale-gesellschaft.ch/dns-query"
        ];

        bootstrap_dns = [
          "1.1.1.1"
        ];

        enable_dnssec = true;
      };

      # -----------------------------------------------------------------------
      # Clients
      # -----------------------------------------------------------------------

      clients.persistent = [
        (mkClient "Pi"     1)
        (mkClient "MacNew" 2)
        (mkClient "MacOld" 3)
        (mkClient "iPhone" 4)
        (mkClient "iPad"   5)
      ];

      # -----------------------------------------------------------------------
      # Filtering and DNS rewrites
      # -----------------------------------------------------------------------

      filtering = {
        protection_enabled = true;
        filtering_enabled = true;
        rewrites_enabled = true;

        rewrites = [
          {
            domain = "adguard.wg";
            answer = serverIPv4;
            enabled = true;
          }
        ];
      };

      filters = [
        {
          enabled = true;
          name = "OISD Big";
          url = "https://big.oisd.nl/";
        }
      ];

      # -----------------------------------------------------------------------
      # Logs and statistics
      # -----------------------------------------------------------------------

      querylog = {
        enabled = true;
        interval = retention;
      };

      statistics = {
        enabled = true;
        interval = retention;
      };
    };
  };

  # ---------------------------------------------------------------------------
  # Firewall
  # ---------------------------------------------------------------------------

  # Only allow access through WireGuard.
  networking.firewall.interfaces.wg0 = {
    allowedTCPPorts = [ webPort dnsPort ];
    allowedUDPPorts = [ dnsPort ];
  };
}
