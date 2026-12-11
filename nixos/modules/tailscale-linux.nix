{ config, lib, ... }:
{
  config = lib.mkIf config.dotfiles.tailscale.enable {
    services.tailscale = {
      enable = true;
      openFirewall = true;
    };

    networking.firewall.trustedInterfaces = [ config.services.tailscale.interfaceName ];

    systemd.services.tailscaled.environment =
      lib.mkIf (config.networking.firewall.backend == "nftables")
        {
          TS_DEBUG_FIREWALL_MODE = "nftables";
        };
  };
}
