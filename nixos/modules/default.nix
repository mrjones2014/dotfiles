{ ... }:
{
  imports = [
    ../../nix/_1password.nix
    ../../nix/unfree.nix
    ./_1password.nix
    ./nginx.nix
    ./proton-backup.nix
    ./qbittorrent.nix
    ./tailscale.nix
  ];
}
