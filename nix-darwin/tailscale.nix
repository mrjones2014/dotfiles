{ config, lib, ... }:
{
  config = lib.mkIf config.dotfiles.tailscale.enable {
    homebrew.casks = [ "tailscale-app" ];
  };
}
