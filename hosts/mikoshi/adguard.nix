{ config, lib, ... }:
let
  filterLists = [
    # The Big List of Hacked Malware Web Sites
    "https://adguardteam.github.io/HostlistsRegistry/assets/filter_9.txt"
    # malicious url blocklist
    "https://adguardteam.github.io/HostlistsRegistry/assets/filter_11.txt"
    # https://oisd.nl, "passes the girlfriend test"
    "https://big.oisd.nl"
    # Native trackers (Windows, Apple, etc.)
    "https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/pro.plus.txt"
  ];
  webuiPort = 9003;
  serviceIPs = import ./tailscale-service-ips.nix;
  ip = import ./ip.nix;
  # mikoshi's own tailnet device IP, serves as the tailnet-wide resolver and the
  # target of the AdGuard DNS rewrites for Tailscale clients (see
  # docs/src/tailscale-services.md). Must remain in bind_hosts.
  mikoshiTailnetIp = "100.127.129.1";
  tailscaleDNSRules = lib.mapAttrsToList (
    name: site:
    let
      ip =
        serviceIPs.${site.tailscaleAccess} or (throw "No Tailscale Service IP for ${site.tailscaleAccess}");
    in
    "|${name}.mjones.network|$dnsrewrite=NOERROR;A;${ip},client=100.64.0.0/10"
  ) config.services.nginx.subdomains;
in
{
  networking.firewall = {
    allowedTCPPorts = [ 53 ];
    allowedUDPPorts = [ 53 ];
  };
  services.nginx.subdomains.adguard.port = webuiPort;
  services.adguardhome = {
    enable = true;
    settings = {
      http.address = "0.0.0.0:${toString webuiPort}";
      users = [
        {
          name = "mat";
          # generated with `nix-shell -p apacheHttpd` followed by `htpasswd -B -C 10 -n -b mat [password here]`
          # NB: Remember to put a space before the command so it doesn't go into shell history!
          password = "$2y$10$BKjlLZTCAgsfEO1L/TJFG.BiirZaHCE8NximCOdD7U5gCq9cz1x1C";
        }
      ];
      dns = {
        # Bind only the interfaces that actually serve DNS clients, instead of
        # *:53, leaving port 53 free on the podman bridge lets aardvark-dns
        # bind 10.88.0.1:53 natively (no dns_bind_port workaround, no DNAT).
        bind_hosts = [
          ip
          mikoshiTailnetIp
        ];
        upstream_dns = [
          "https://base.dns.mullvad.net/dns-query"
          "https://dns.quad9.net/dns-query"
        ];
        anonymize_client_ip = false;
      };
      tls = {
        enabled = true;
        server_name = "adguard.mjones.network";
        force_https = true;
        # since its behind a reverse proxy, nginx takes care of encryption
        allow_unencrypted_doh = true;
      };
      filtering = {
        protection_enabled = true;
        filtering_enabled = true;
      };
      filters = map (url: {
        inherit url;
        enabled = true;
      }) filterLists;
      user_rules = [
        "@@||godotengine.org^$important,document"
        "||comparative-mollusk-y0a4rcrnmuyekxc7u0ajsvh7.herokudns.com^"
        "||data.1passwordservices.com^"
        "||telemetry.1passwordservices.com^"
        "||core-sentry.1passwordservices.com^"
        "||b5x-sentry.1passwordservices.com^"
        "||web-ui-sentry.1passwordservices.com^"
        "||sst.1passwordservices.com^"
        "||ctel.1passwordservices.com^"
        "||csp.1passwordservices.com^"
      ]
      ++ tailscaleDNSRules;
    };
  };
}
