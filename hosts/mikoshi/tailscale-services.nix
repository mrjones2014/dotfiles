{
  services.nginx.tailscale = {
    enable = true;
    accessLevels = {
      household.port = 41009;
      media.port = 41010;
    };
  };
}
