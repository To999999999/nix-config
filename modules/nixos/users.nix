{ config, username, ... }:

{
  # ---------------------------------------------------------------------------
  # Secrets
  # ---------------------------------------------------------------------------

  sops.secrets = {
    "ssh-authorized-keys-${username}" = {
      sopsFile = ../../secrets/ssh.yaml;
      key = "authorized-keys";

      owner = username;
      mode = "0400";
    };

    "user-password-${username}" = {
      sopsFile = ../../secrets/users.yaml;
      key = "password-hash";

      neededForUsers = true;
      mode = "0400";
    };
  };

  # ---------------------------------------------------------------------------
  # User
  # ---------------------------------------------------------------------------

  users.mutableUsers = false;

  users.users.${username} = {
    isNormalUser = true;

    # Keep file ownership consistent across installations.
    uid = 1001;

    hashedPasswordFile =
      config.sops.secrets."user-password-${username}".path;

    extraGroups = [
      "wheel"
      "networkmanager"
      "keys"
    ];
  };

  # ---------------------------------------------------------------------------
  # SSH authentication
  # ---------------------------------------------------------------------------

  services.openssh.authorizedKeysFiles = [
    "/run/secrets/ssh-authorized-keys-%u"
  ];
}
