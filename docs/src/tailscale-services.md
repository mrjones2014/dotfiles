# Tailscale Services on Mikoshi

Three Tailscale Services provide separate access boundaries. Each accepts TCP
443 and forwards the original TLS connection to nginx on Mikoshi:

| Service | nginx destination | Intended access |
| --- | --- | --- |
| `svc:admin` | Shared listener on `127.0.0.1:443` | Owner only |
| `svc:household` | Isolated listener on `127.0.0.1:41009` | Owner and household |
| `svc:media` | Isolated listener on `127.0.0.1:41010` | Owner, household users, and `tag:media` devices |

The shared `svc:admin` listener can serve every nginx vhost, so it must remain
owner-only. An unexpected HTTP Host on an isolated listener is rejected with
HTTP 421. Anyone granted access to `svc:media` can reach both Jellyfin and
Seerr; the applications' own logins still apply. The `household` access level
uses the `svc:household` Service name and groups services intended for your direct
household.

These restrictions apply only to the Tailscale path. Existing LAN and WireGuard
paths remain unchanged and may provide broader access.

## DNS

AdGuard generates an exact-hostname DNS rewrite for each nginx subdomain from
its `tailscaleAccess` setting. Queries arriving from Tailscale IPv4 addresses
(`100.64.0.0/10`) receive the relevant Service's IPv4 address. LAN and router
queries keep their existing answers, so the public wildcard can remain unchanged.
This depends on AdGuard seeing the original Tailscale source address; verify
forwarded queries from each family router separately. DNS is not an access
control: Tailscale grants and the isolated nginx listeners enforce access.

The assigned Service IPs are recorded in
`hosts/mikoshi/tailscale-service-ips.nix`. If a Service is recreated and its
address changes, update that mapping before deploying. To use the rewrites,
configure Tailscale clients to use Mikoshi's
device IP as their DNS server and allow them TCP and UDP port 53 in the
tailnet policy. The Tailscale Service IPs only serve TCP 443, not DNS.

After deploying, check the answers from both networks, for example:

```sh
dig @100.127.129.1 jellyfin.mjones.network A +short  # media Service IP
dig @192.168.1.6 jellyfin.mjones.network A +short   # existing LAN answer
dig @192.168.1.1 jellyfin.mjones.network A +short   # home router answer
```

Also test the actual browser and app connections, the other access levels, and
the family routers. Existing AdGuard DNS rewrites may take precedence over
filtering rules; check for conflicts and account for DNS caches. The generated
rules return IPv4 answers; matching AAAA queries may return no answer. AdGuard's
configured `user_rules` are Nix-managed and can replace rules changed in its UI
when the service restarts, so save any UI-only rules before deploying.

## Adding a new service

Declare the vhost and its intended access level together:

```nix
services.nginx.subdomains.example = {
  port = 12345;
  tailscaleAccess = "household";
};
```

`tailscaleAccess` defaults to `"admin"`. Use `"household"` for the owner and
household users, or `"media"` for those users plus the `tag:media` devices,
provided the Tailscale policy grants that access. The nginx module groups each
vhost into its level's listener and declares the corresponding Tailscale
Service. Give redirect vhosts their intended level explicitly too; they do not
automatically inherit the target's level.

The stable listener ports and Service names are configured once in
`hosts/mikoshi/tailscale-services.nix`. An app using an existing access level
needs no new Tailscale Service. For a new access level, define a unique port
and Service name there, create the Service in Tailscale, add its assigned IP to
`hosts/mikoshi/tailscale-service-ips.nix`, and update the grants and policy
tests. Do not renumber existing ports; verify that nothing else on Mikoshi uses
a new port. Only levels assigned to at least one vhost are
advertised: moving or removing the last vhost withdraws that level's host-side
endpoint on the next switch, so migrate DNS and clients first.

Run `nh os switch`, approve Mikoshi as the Service host if needed, and test
the virtual IP. 

Nix checks that access levels have unique listener ports and Service names; it
cannot detect an unrelated process already using a port on the running host.
The `tailscale-nginx` flake check validates mappings and vhost isolation, but
does not replace runtime or Tailscale-policy tests.
