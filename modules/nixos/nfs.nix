{ lib, ... }:

let
  # WireGuard networks allowed to access the NFS server.
  ipv4Subnet = "10.7.0.0/24";
  ipv6Subnet = "fd42:42:42::/64";

  # Common permissions for all exported directories.
  commonOptions = lib.concatStringsSep "," [
    "rw"
    "insecure"
    "no_subtree_check"
    "all_squash"
    "anonuid=1001"
    "anongid=100"
  ];

  rootOptions = "${commonOptions},fsid=0";
  backupOptions = "${commonOptions},sync";

in
{
  # ---------------------------------------------------------------------------
  # NFS server
  # ---------------------------------------------------------------------------

  services.nfs = {
    server = {
      enable = true;

      exports = ''
        /srv/nfs ${ipv4Subnet}(${rootOptions}) ${ipv6Subnet}(${rootOptions})
        /srv/nfs/Backup ${ipv4Subnet}(${backupOptions}) ${ipv6Subnet}(${backupOptions})
      '';
    };

    # Only support NFSv4.
    settings.nfsd = {
      vers3 = false;
      vers4 = true;

      "vers4.0" = true;
      "vers4.1" = true;
      "vers4.2" = true;
    };
  };

  # ---------------------------------------------------------------------------
  # Firewall
  # ---------------------------------------------------------------------------

  networking.firewall.interfaces.wg0.allowedTCPPorts = [ 2049 ];
}
