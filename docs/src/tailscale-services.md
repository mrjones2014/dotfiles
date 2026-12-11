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

## First-time setup

### 1. Define the Services

In [Tailscale Services](https://login.tailscale.com/admin/services), select
**Advertise → Define a Service**. Create these names with endpoint `tcp:443`;
Tailscale displays them with the `svc:` prefix:

```text
admin
household
media
```

Defining a Service assigns it a virtual IP but does not grant access. These
are web endpoints only; Samba, SSH, DNS, HomeKit and other LAN services are
not exposed as Tailscale Services here.

### 2. Configure the policy

In [Access controls](https://login.tailscale.com/admin/acls), define
`tag:mikoshi` for the host and `tag:media` for the network appliances at your
parents' and sister's homes. Invite household members as separate users and use
their actual Tailscale logins in the policy. Do not share the owner's account
with them.

Save a copy of the current policy and verify WireGuard or local console access
before changing it. Tagging Mikoshi changes it from a user-owned to a tag-owned
device, so user-ownership-based rules such as `autogroup:self` no longer apply.

Merge rules with the existing policy rather than replacing it without review:

- My user-owned devices: access to Mikoshi and all three Services.
- Household user accounts: `svc:household` and `svc:media` on TCP 443.
- `tag:media`: `svc:media` on TCP 443.

For example, the relevant portions of a policy could look like this. Replace
the example login and merge the entries into your existing `tagOwners` and
`grants`; this is **not** a complete policy to paste over the existing one:

```json
{
  "tagOwners": {
    "tag:mikoshi": ["autogroup:owner"],
    "tag:media": ["autogroup:owner"]
  },
  "grants": [
    { "src": ["autogroup:owner"], "dst": ["*"], "ip": ["*"] },
    { "src": ["user@example.com"], "dst": ["svc:household", "svc:media"], "ip": ["tcp:443"] },
    {
      "src": ["tag:media"],
      "dst": ["svc:media"],
      "ip": ["tcp:443"]
    }
  ]
}
```

`autogroup:owner` identifies the owner's user-owned devices, not tagged nodes.
The `household`/`media` names group nginx vhosts; they do **not** create or
enforce tailnet grants. Household includes media only because the policy
explicitly grants household users both Services. `tag:media` identifies
devices; it is distinct from the `svc:media` destination and the `media`
nginx access level despite sharing the name.
Remove or narrow any rule that grants other identities access to `svc:household`, or
grants a `tag:media` device or household user broader access than intended. Check
both `acls` and `grants`, including wildcard, group and tagged-device rules:
Tailscale combines them, and a more specific grant cannot override an allow-all
rule. Preserve other required device, routing and SSH rules. If the family
routers or household users must use Mikoshi's AdGuard DNS over the tailnet,
separately grant the appropriate source TCP and UDP port 53 to `tag:mikoshi`
and verify the DNS configuration.

Add [policy tests](https://tailscale.com/docs/reference/syntax/policy-file#tests)
before saving. After replacing the example login, merge the entries from this
array into the existing `tests` array:

```json
[
  {
    "src": "tag:media",
    "proto": "tcp",
    "accept": ["svc:media:443"],
    "deny": ["svc:household:443", "svc:admin:443", "tag:mikoshi:22", "tag:mikoshi:443", "tag:mikoshi:445"]
  },
  {
    "src": "user@example.com",
    "proto": "tcp",
    "accept": ["svc:household:443", "svc:media:443"],
    "deny": ["svc:admin:443", "tag:mikoshi:22", "tag:mikoshi:443", "tag:mikoshi:445"]
  }
]
```

Also add tests using your own actual login to ensure you can reach the Services
and Mikoshi's SSH port, and test that any other existing user or tagged identity
is denied `svc:household`. These examples test the Tailscale network path, not access
through WireGuard or the LAN.

### 3. Tag, deploy, and approve

After the Services and access policy exist, apply `tag:mikoshi` to Mikoshi in
**Machines** and verify your access. Then deploy the Nix configuration:

```sh
nh os switch
```

The NixOS module applies `tailscale serve set-config --all`, replacing all
Tailscale Service endpoint mappings hosted by this daemon, including any
configured manually. It does not create Services or change the tailnet policy.

In **Services**, open each Service and approve Mikoshi as a host. An optional
`autoApprovers.services` policy can approve `tag:mikoshi` automatically instead.
Check that each Service shows as connected and inspect Mikoshi if it does not:

```sh
systemctl status tailscale-serve.service
journalctl -u tailscale-serve.service -b
tailscale serve get-config --all
```

If the unit failed before Tailscale was logged in or while prerequisites were
missing, resolve the reported problem and run
`sudo systemctl restart tailscale-serve.service` to reapply the configuration.

Enroll the family routers as `tag:media` devices only after the restrictive
policy is in place. Use a tagged enrollment key if the router supports it. If
enrolling it as the owner and tagging it afterward, keep its clients isolated
from Tailscale until the tag is applied and verified; the untagged router would
otherwise inherit the owner's access.

If LAN clients use a router's Tailscale connection, enable and verify its
routing/masquerading: Tailscale must see traffic as coming from the tagged
router for that grant to apply. Everyone using that connection shares the
router's access; the tag does not identify individual people. Household members
need their own Tailscale connection to use their individual household grants.

### 4. Test without changing DNS

From a Tailscale-connected device allowed to use media, replace `<MEDIA_IP>`
with the Service's IPv4 address and run:

```sh
curl --resolve 'jellyfin.mjones.network:443:<MEDIA_IP>' \
  https://jellyfin.mjones.network/
```

This connects to the Service IP but sends the vanity hostname for TLS and
HTTP. Connecting to `https://<MEDIA_IP>/` directly does not match the wildcard
certificate. Test `seerr` using the same media IP, `home` using the `household`
Service IP, and admin hostnames against the `admin` Service IP.

Verify isolation on a restricted Service IP. Both an unexpected HTTP Host and
an unexpected TLS name/HTTP Host must return 421, not another app:

```sh
curl -i --resolve 'jellyfin.mjones.network:443:<MEDIA_IP>' \
  -H 'Host: paperless.mjones.network' https://jellyfin.mjones.network/
curl -i --resolve 'paperless.mjones.network:443:<MEDIA_IP>' \
  https://paperless.mjones.network/
```

Check the `jellyseerr` redirect with the media Service IP:

```sh
curl -I --resolve 'jellyseerr.mjones.network:443:<MEDIA_IP>' \
  https://jellyseerr.mjones.network/
```

It should return 301 with a `Location` under `https://seerr.mjones.network`.
Test from the actual identities too: household users can reach `svc:household` and
`svc:media`; each tagged router can reach `svc:media` but not Home Assistant,
`svc:admin`, or Mikoshi's general endpoint. A DNS failure alone does not prove
a connection is denied. Check that the original LAN listener, WireGuard access,
HomeKit, and application-specific behavior such as WebSockets still work.

### 5. Move DNS later

Keep the existing Cloudflare records until the travel router **and its LAN
clients** can reach the Tailscale Service IPs. Check home devices that don't run
Tailscale too. Then point the restricted hostnames at their respective Service
IPv4 addresses using **DNS-only** Cloudflare A records. The remaining admin
hostnames can point to the admin Service IP; `jellyfin`, `seerr` and `jellyseerr`
use the media Service IP. Existing exact-name DNS records take precedence over a
wildcard, so review the zone first. Test for DNS-rebinding protection, allow
for DNS caching, and keep WireGuard available while migrating.

## Add a web application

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
