{ config, lib, ... }:
let
  # Define the subdomain configuration options
  subdomainType = lib.types.submodule {
    options = {
      port = lib.mkOption {
        type = lib.types.nullOr lib.types.port;
        default = null;
        description = "Port to proxy to.";
      };
      redirectTo = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "If set, redirect all requests to this URL (301). Mutually exclusive with port.";
      };
      default = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Whether this is the default subdomain.";
      };
      useLongerTimeout = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Whether to use longer proxy timeout settings for this subdomain.";
      };
      allowLargeUploads = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Whether to allow large file uploads for this subdomain.";
      };
      address = lib.mkOption {
        type = lib.types.str;
        default = "127.0.0.1";
        description = "Address to proxy to (default: 127.0.0.1)";
      };
      healthPath = lib.mkOption {
        type = lib.types.str;
        default = "/";
        description = "Path that answers 200 without authentication, for uptime checks.";
      };
      tailscaleAccess = lib.mkOption {
        type = lib.types.nonEmptyStr;
        default = "admin";
        example = "household";
        description = ''
          Tailscale access level for this subdomain. Non-admin levels must be
          configured in services.nginx.tailscale.accessLevels. The corresponding
          Tailscale control-plane grants must be configured separately.
        '';
      };
    };
  };

  cfg = config.services.nginx.subdomains;
  tailscaleCfg = config.services.nginx.tailscale;

  # Get all subdomain names where default = true
  defaultSubdomains = lib.filterAttrs (_: v: v.default) cfg;
  tailscaleSubdomains = lib.filterAttrs (_: v: v.tailscaleAccess != "admin") cfg;
  usedAccessLevels = lib.unique (lib.mapAttrsToList (_: v: v.tailscaleAccess) tailscaleSubdomains);
  usedLevels = lib.filterAttrs (
    name: _: builtins.elem name usedAccessLevels
  ) tailscaleCfg.accessLevels;
  configuredLevels = builtins.attrValues tailscaleCfg.accessLevels;
  tailscalePorts = map (level: level.port) configuredLevels;
  tailscaleServiceNames = map (level: level.serviceName) configuredLevels;

  siteLocations = s: {
    locations."/" =
      if s.redirectTo != null then
        { return = "301 ${s.redirectTo}$request_uri"; }
      else
        {
          proxyPass = "http://${s.address}:${toString s.port}";
          proxyWebsockets = true;
          extraConfig =
            (lib.optionalString s.useLongerTimeout ''
              proxy_read_timeout 180s;
              proxy_connect_timeout 60s;
              proxy_send_timeout 60s;
            '')
            + (lib.optionalString s.allowLargeUploads ''
              client_max_body_size 1G;
              proxy_request_buffering off;
            '');
        };
  };
in
{
  imports = [
    (lib.mkAliasOptionModule [ "dotfiles" "nginx" "subdomains" ] [ "services" "nginx" "subdomains" ])
  ];

  options.services.nginx.subdomains = lib.mkOption {
    type = lib.types.attrsOf subdomainType;
    description = ''
      Proxy the given subdomain to the specified port.
      Configure with an attribute set containing port and optional settings.
    '';
    example = {
      "api" = {
        port = 8080;
        useLongerTimeout = true;
      };
      "myapp" = {
        port = 9090;
        default = true;
        allowLargeUploads = true;
      };
    };
  };

  options.services.nginx.tailscale = {
    enable = lib.mkEnableOption "Tailscale access levels for nginx virtual hosts";
    accessLevels = lib.mkOption {
      default = { };
      description = ''
        Non-admin access levels with stable loopback listener ports and
        Tailscale Service names. Access grants are managed in Tailscale.
      '';
      type = lib.types.attrsOf (
        lib.types.submodule (
          { name, ... }:
          {
            options = {
              port = lib.mkOption {
                type = lib.types.port;
                description = "Loopback TLS listener port for this access level.";
              };
              serviceName = lib.mkOption {
                type = lib.types.strMatching "[a-z][a-z0-9-]*";
                default = name;
                description = "Tailscale Service name without the svc: prefix.";
              };
            };
          }
        )
      );
    };
  };

  config = lib.mkIf (cfg != { }) {
    assertions = [
      {
        assertion = (lib.length (lib.attrNames defaultSubdomains)) <= 1;
        message = "Only one subdomain may have default = true.";
      }
      {
        assertion = lib.all (
          name:
          let
            s = cfg.${name};
          in
          (s.port != null && s.redirectTo == null) || (s.port == null && s.redirectTo != null)
        ) (lib.attrNames cfg);
        message = "Each subdomain must set exactly one of 'port' or 'redirectTo'.";
      }
      {
        assertion =
          !tailscaleCfg.enable
          || lib.all (name: builtins.hasAttr name tailscaleCfg.accessLevels) usedAccessLevels;
        message = "Each non-admin nginx Tailscale access level must be configured in services.nginx.tailscale.accessLevels.";
      }
      {
        assertion = tailscaleCfg.enable || usedAccessLevels == [ ];
        message = "Non-admin nginx Tailscale access levels require services.nginx.tailscale.enable.";
      }
      {
        assertion = !(builtins.hasAttr "admin" tailscaleCfg.accessLevels);
        message = "The admin Tailscale access level uses the shared nginx listener and cannot be redefined.";
      }
      {
        assertion = lib.all (port: port > 1023) tailscalePorts;
        message = "Tailscale nginx listeners must use unprivileged ports.";
      }
      {
        assertion = builtins.length tailscalePorts == builtins.length (lib.unique tailscalePorts);
        message = "Each Tailscale nginx access level must have a unique listener port.";
      }
      {
        assertion =
          !(builtins.elem "admin" tailscaleServiceNames)
          && builtins.length tailscaleServiceNames == builtins.length (lib.unique tailscaleServiceNames);
        message = "Tailscale nginx access levels must have unique Service names other than admin.";
      }
    ];

    networking.firewall = {
      allowedTCPPorts = [
        80
        443
      ];
      allowedUDPPorts = [
        80
        443
      ];
    };
    age.secrets.cloudflare_certbot_token = {
      rekeyFile = ../../secrets/cloudflare_certbot_token.age;
      owner = "acme";
    };
    services.nginx = {
      enable = true;
      recommendedProxySettings = true;
      recommendedTlsSettings = true;
      recommendedBrotliSettings = true;
      recommendedGzipSettings = true;
      recommendedOptimisation = true;
      proxyTimeout = "180s";
      # send access logs to journal instead of /var/log/nginx/access.log
      commonHttpConfig = "access_log syslog:server=unix:/dev/log;";

      virtualHosts =
        lib.mapAttrs' (
          subdomain: s:
          lib.nameValuePair "${subdomain}.mjones.network" (
            {
              inherit (s) default;
              forceSSL = true;
              useACMEHost = "mjones.network";
            }
            // siteLocations s
          )
        ) cfg
        // lib.optionalAttrs tailscaleCfg.enable (
          lib.mapAttrs' (
            subdomain: s:
            lib.nameValuePair "tailscale-${subdomain}" (
              {
                serverName = "${subdomain}.mjones.network";
                onlySSL = true;
                useACMEHost = "mjones.network";
                listen = [
                  {
                    addr = "127.0.0.1";
                    port = lib.attrByPath [ s.tailscaleAccess "port" ] 0 tailscaleCfg.accessLevels;
                    ssl = true;
                  }
                ];
                # Only vhosts with the same access level share this listener.
                extraConfig = ''
                  if ($host != "${subdomain}.mjones.network") { return 421; }
                '';
              }
              // siteLocations s
            )
          ) tailscaleSubdomains
        );
    };
    services.tailscale.serve = lib.mkIf tailscaleCfg.enable {
      enable = true;
      services =
        lib.mapAttrs' (
          _: level:
          lib.nameValuePair level.serviceName {
            endpoints."tcp:443" = "tcp://127.0.0.1:${toString level.port}";
          }
        ) usedLevels
        // {
          admin.endpoints."tcp:443" = "tcp://127.0.0.1:443";
        };
    };
    security.acme = {
      acceptTerms = true;
      certs."mjones.network" = {
        inherit (config.services.nginx) group;
        email = "certs@mjones.network";
        domain = "*.mjones.network";
        dnsProvider = "cloudflare";
        dnsResolver = "1.1.1.1:53";
        environmentFile = config.age.secrets.cloudflare_certbot_token.path;
      };
    };
  };
}
