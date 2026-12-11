{ pkgs, config }:
let
  inherit (pkgs) lib;
  nginx = config.services.nginx;
  subdomains = lib.filterAttrs (_: v: v.tailscaleAccess != "admin") nginx.subdomains;
  services = config.services.tailscale.serve.services;
  vhosts = nginx.virtualHosts;
  names = builtins.attrNames subdomains;
  dnsRules = config.services.adguardhome.settings.user_rules;
  serviceIPs = import ../hosts/mikoshi/tailscale-service-ips.nix;
  expectedDNSRule =
    name: site:
    "|${name}.mjones.network|$dnsrewrite=NOERROR;A;${
      serviceIPs.${site.tailscaleAccess}
    },client=100.64.0.0/10";

  isolated =
    name:
    let
      access = subdomains.${name}.tailscaleAccess;
      level = nginx.tailscale.accessLevels.${access};
      host = "${name}.mjones.network";
      vhost = vhosts."tailscale-${name}";
      original = vhosts.${host};
      group = lib.filterAttrs (_: site: site.tailscaleAccess == access) subdomains;
      groupVhosts = map (member: "tailscale-${member}") (builtins.attrNames group);
      otherVhosts = lib.filterAttrs (other: _: !(builtins.elem other groupVhosts)) vhosts;
      usesPort = other: lib.any (listen: listen.port == level.port) other.listen;
    in
    services.${level.serviceName}.endpoints == {
      "tcp:443" = "tcp://127.0.0.1:${toString level.port}";
    }
    && vhost.serverName == host
    && vhost.serverAliases == [ ]
    && vhost.onlySSL
    && vhost.useACMEHost == "mjones.network"
    && builtins.length vhost.listen == 1
    && (builtins.head vhost.listen).addr == "127.0.0.1"
    && (builtins.head vhost.listen).port == level.port
    && (builtins.head vhost.listen).ssl
    && lib.hasInfix ''if ($host != "${host}") { return 421; }'' vhost.extraConfig
    && vhost.locations."/".proxyPass == original.locations."/".proxyPass
    && vhost.locations."/".proxyWebsockets == original.locations."/".proxyWebsockets
    && vhost.locations."/".return == original.locations."/".return
    && vhost.locations."/".extraConfig == original.locations."/".extraConfig
    && lib.all (vhost: !usesPort vhost) (builtins.attrValues otherVhosts);
in
assert lib.assertMsg nginx.tailscale.enable "Tailscale nginx access levels must be enabled";
assert lib.assertMsg (lib.all (
  name:
  builtins.hasAttr nginx.tailscale.accessLevels.${subdomains.${name}.tailscaleAccess}.serviceName
    services
) names) "A Tailscale nginx listener has no matching Service";
assert lib.assertMsg (lib.all isolated names)
  "A Tailscale nginx listener is not isolated or does not match its vhost";
assert lib.assertMsg (lib.all
  (name: builtins.elem (expectedDNSRule name nginx.subdomains.${name}) dnsRules)
  (builtins.attrNames nginx.subdomains)
) "Every nginx subdomain must have a Tailscale-only DNS rewrite for its access level";
assert lib.assertMsg (
  nginx.tailscale.accessLevels.household.serviceName == "household"
  && nginx.subdomains.home.tailscaleAccess == "household"
  && lib.all (name: nginx.subdomains.${name}.tailscaleAccess == "media") [
    "jellyfin"
    "seerr"
    "jellyseerr"
  ]
) "Home Assistant and media must use their intended access levels";
assert lib.assertMsg (
  services.admin.endpoints == {
    "tcp:443" = "tcp://127.0.0.1:443";
  }
  && nginx.defaultListen == [ ]
  && builtins.elem "0.0.0.0" nginx.defaultListenAddresses
  && nginx.defaultSSLListenPort == 443
  && lib.all (
    name:
    let
      vhost = vhosts."${name}.mjones.network";
    in
    vhost.forceSSL && vhost.listen == [ ]
  ) (builtins.attrNames nginx.subdomains)
) "The Tailscale admin endpoint must forward to the existing shared nginx HTTPS listener";
pkgs.runCommand "tailscale-nginx-check" { } ''
  touch "$out"
''
