{ config, pkgs, ... }:
{
  users.users.mat = {
    name = "mat";
    home = "/Users/mat";
    shell = pkgs.fish;
  };
  system.primaryUser = config.users.users.mat.name;
  system.stateVersion = 6;
  dotfiles.tailscale.enable = true;
  homebrew.casks = [
    "proton-mail-bridge"
    "todoist-app"
    "unifi-identity-endpoint"
  ];
}
