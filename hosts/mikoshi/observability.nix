{ config, lib, ... }:
let
  homarrStateDir = "/var/lib/homarr";
  homarrPort = 9090;
  dashdotPort = 9091;
  gatusPort = 3001;

  # dynamically configure gatus status pages
  toTitleCase =
    str:
    let
      firstChar = builtins.substring 0 1 str;
      restChars = builtins.substring 1 (builtins.stringLength str) str;
    in
    lib.strings.toUpper firstChar + restChars;
  applyOverrides =
    overrides: subdomain:
    if lib.hasAttr subdomain overrides then overrides.${subdomain} else toTitleCase subdomain;
  nginxSubdomains = config.services.nginx.subdomains;
  subdomainOverrides = {
    # By default it will just capitalize the first letter
    # of the subdomain. Customize subdomain -> Title mapping here.
    qbittorrent = "qBitTorrent";
    home = "Home Assistant";
    zwave = "Z-Wave Network";
    hermes-api = "Hermes API";
    hermes = "Hermes Webapp";
  };

  # Generate the Gatus endpoints configuration
  gatusEndpoints = lib.attrsets.mapAttrsToList (
    name: subdomain:
    let
      title = applyOverrides subdomainOverrides name;
    in
    {
      name = title;
      url = "https://${name}.mjones.network${subdomain.healthPath}";
      interval = "2m";
      conditions = [
        "[STATUS] == 200"
        "[RESPONSE_TIME] < 1500"
      ];
      alerts = [
        {
          enabled = true;
          type = "discord";
          failure-threshold = 4;
          success-threshold = 2;
          send-on-resolved = true;
          description = title;
        }
      ];
    }
  ) nginxSubdomains;
in
{
  services.nginx.subdomains = {
    uptime.port = gatusPort;
    dashdot.port = dashdotPort;
    homarr = {
      port = homarrPort;
      default = true;
    };
  };
  services = {
    gatus = {
      enable = true;
      environmentFile = config.age.secrets.discord_webhook_env.path;
      settings = {
        web.port = gatusPort;
        endpoints = gatusEndpoints;
        alerting.discord.webhook-url = "\${DISCORD_WEBHOOK_URL}";
      };
    };
  };

  age.secrets.discord_webhook_env = {
    rekeyFile = ../../secrets/discord_webhook_env.age;
    owner = config.services.paperless.user;
  };

  systemd.tmpfiles.rules = [ "d ${homarrStateDir} 0750 root root -" ];
  age.secrets.homarr_env.rekeyFile = ../../secrets/homarr_env.age;
  virtualisation.oci-containers.containers.homarr = {
    autoStart = true;
    image = "ghcr.io/homarr-labs/homarr:latest";
    ports = [ "${toString homarrPort}:7575" ];
    volumes = [ "${homarrStateDir}:/appdata" ];
    environment.DEFAULT_COLOR_SCHEME = "dark";
    environmentFiles = [ config.age.secrets.homarr_env.path ];
  };

  virtualisation.oci-containers.containers.dashdot = {
    autoStart = true;
    image = "mauricenino/dashdot";
    ports = [ "${toString dashdotPort}:3001" ];
    volumes = [ "/:/mnt/host:ro" ];
    extraOptions = [ "--privileged=true" ];
    environment = {
      DASHDOT_PAGE_TITLE = "Dashboard";
      DASHDOT_USE_IMPERIAL = "true";
      DASHDOT_ALWAYS_SHOW_PERCENTAGES = "true";
      DASHDOT_OVERRIDE_OS = "NixOS";
      DASHDOT_OVERRIDE_ARCH = "x86";
      DASHDOT_CUSTOM_HOST = config.networking.hostName;
      DASHDOT_SHOW_HOST = "true";
      # Show media drives as combined MergerFS storage capacity
      DASHDOT_FS_DEVICE_FILTER = "sdc,sdd";
      # first column of `df` output to get this name
      DASHDOT_FS_VIRTUAL_MOUNTS = "media-pool";
      # un-ignore fuse.mergerfs filesystem type
      DASHDOT_FS_TYPE_FILTER = "cifs,9p,fuse.rclone,nfs4,iso9660,fuse.shfs,autofs";
    };
  };
}
