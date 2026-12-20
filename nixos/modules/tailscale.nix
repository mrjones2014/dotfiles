{ config, lib, ... }:
{
  options.dotfiles.tailscale.enable = lib.mkEnableOption "Tailscale server config";
  config = lib.mkIf config.dotfiles.tailscale.enable {
    services.tailscale = {
      enable = true;
      openFirewall = true;
      interfaceName = lib.mkDefault "tailscale0";
    };

    networking.firewall.trustedInterfaces = [ config.services.tailscale.interfaceName ];

    systemd.services.tailscaled.environment =
      lib.mkIf (config.networking.firewall.backend == "nftables")
        {
          TS_DEBUG_FIREWALL_MODE = "nftables";
        };
  };
}
