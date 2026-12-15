{ config, ... }:
let
  cleanuparr_port = 11011;
  cleanuparr_data_dir = "/var/lib/cleanuparr";
  cleanuparr_guid = 1432;
  profilarr_guid = 1456;
  profilarr_data_dir = "/var/lib/profilarr";
  profilarr_port = 6868;
  ip = import ./ip.nix;
in
{
  dotfiles.qbittorrent = {
    enable = true;
    dataDir = "/mnt/jellyfin";
    namespaceAddress = "192.168.15.1";
    namespaceAddressIPv6 = "fd93:9701:1d00::2";
    wireguardConfigFile = ../../secrets/proton_wireguard_conf_server.age;
    sessionSettings = {
      GlobalMaxSeedingMinutes = -1;
      MaxActiveTorrents = -1;
      MaxActiveDownloads = 8;
      MaxActiveUploads = -1;
    };
  };
  services.nginx.subdomains = {
    qbittorrent = {
      address = config.dotfiles.qbittorrent.namespaceAddress;
      port = config.dotfiles.qbittorrent.webuiPort;
    };
    # jellyfin doesn't let you configure port via Nix, so just use the default value here
    # see: https://jellyfin.org/docs/general/networking/index.html
    jellyfin = {
      port = 8096;
      tailscaleAccess = "media";
    };
    seerr = {
      port = config.services.seerr.port;
      tailscaleAccess = "media";
    };
    jellyseerr = {
      redirectTo = "https://seerr.mjones.network";
      tailscaleAccess = "media";
    };
    prowlarr = {
      inherit (config.services.prowlarr.settings.server) port;
      useLongerTimeout = true;
    };
    sonarr = {
      inherit (config.services.sonarr.settings.server) port;
      useLongerTimeout = true;
    };
    radarr = {
      inherit (config.services.radarr.settings.server) port;
      useLongerTimeout = true;
    };
    bazarr = {
      port = config.services.bazarr.settings.general.port;
      useLongerTimeout = true;
    };
    cleanuparr.port = cleanuparr_port;
    profilarr.port = profilarr_port;
  };
  services = {
    jellyfin = {
      enable = true;
      hardwareAcceleration = {
        enable = true;
        type = "vaapi";
        device = "/dev/dri/renderD128";
      };

    };
    seerr.enable = true;
    prowlarr.enable = true;
    sonarr.enable = true;
    radarr.enable = true;
    bazarr.enable = true;
  };

  # cleanuparr + profilarr container users
  users = {
    users = {
      cleanuparr = {
        isSystemUser = true;
        group = "cleanuparr";
        uid = cleanuparr_guid;
      };
      profilarr = {
        isSystemUser = true;
        group = "profilarr";
        uid = profilarr_guid;
      };
    };
    groups = {
      cleanuparr.gid = cleanuparr_guid;
      profilarr.gid = profilarr_guid;
    };
  };

  systemd.tmpfiles.rules = [
    "d ${cleanuparr_data_dir} 0750 cleanuparr cleanuparr -"
    "d ${profilarr_data_dir} 0750 profilarr profilarr -"
  ];
  virtualisation.oci-containers.containers = {
    cleanuparr = {
      image = "ghcr.io/cleanuparr/cleanuparr:latest";
      autoStart = true;
      ports = [ "${toString cleanuparr_port}:11011" ];
      volumes = [
        "${cleanuparr_data_dir}:/config"
        "/mnt/jellyfin/media:/mnt/jellyfin/media"
      ];

      environment = {
        PORT = toString cleanuparr_port;
        PUID = toString config.users.users.cleanuparr.uid;
        PGID = toString config.users.groups.cleanuparr.gid;
        TZ = "Etc/UTC";
      };

      extraOptions = [
        "--add-host=sonarr.mjones.network:${ip}"
        "--add-host=radarr.mjones.network:${ip}"
        "--add-host=qbittorrent.mjones.network:${ip}"
      ];
    };

    profilarr = {
      image = "ghcr.io/dictionarry-hub/profilarr:latest";
      autoStart = true;
      ports = [ "${toString profilarr_port}:${toString profilarr_port}" ];
      volumes = [ "${profilarr_data_dir}:/config" ];
      environment = {
        ORIGIN = "https://profilarr.mjones.network";
        PUID = toString config.users.users.profilarr.uid;
        PGID = toString config.users.groups.profilarr.gid;
        TZ = "Etc/UTC";
        UMASK = "022";
      };
      extraOptions = [
        "--add-host=sonarr.mjones.network:${ip}"
        "--add-host=radarr.mjones.network:${ip}"
      ];
    };
  };
}
