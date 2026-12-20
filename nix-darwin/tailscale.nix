{ config, lib, ... }:
{
  options.dotfiles.tailscale.enable = lib.mkEnableOption "Tailscale Darwin client";
  config = lib.mkIf config.dotfiles.tailscale.enable {
    homebrew.casks = [ "tailscale-app" ];
  };
}
