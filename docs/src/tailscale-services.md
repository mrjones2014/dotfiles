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
and Service name there, create the Service in Tailscale, and update the grants
and policy tests. Do not renumber existing ports; verify that nothing else on
Mikoshi uses a new port. Only levels assigned to at least one vhost are
advertised: moving or removing the last vhost withdraws that level's host-side
endpoint on the next switch, so migrate DNS and clients first.

Run `nh os switch`, approve Mikoshi as the Service host if needed, and test
the virtual IP and forged-host isolation as above. Only when clients can route
to it, create or update the hostname's DNS-only Cloudflare A record. Existing
exact-name records take precedence over a wildcard; check the zone first.

Nix checks that access levels have unique listener ports and Service names; it
cannot detect an unrelated process already using a port on the running host.
The `tailscale-nginx` flake check validates mappings and vhost isolation, but
does not replace runtime or Tailscale-policy tests. The older
`dotfiles.nginx.subdomains` name remains an alias for compatibility.
