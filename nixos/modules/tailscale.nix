{ lib, ... }:
{
  options.dotfiles.tailscale.enable = lib.mkEnableOption "Tailscale";
}
