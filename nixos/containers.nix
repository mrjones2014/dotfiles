{ pkgs, ... }:
{
  virtualisation = {
    oci-containers.backend = "podman";
    podman.defaultNetwork.settings.dns_enabled = true;
  };
  systemd = {
    services.podman-auto-update = {
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${pkgs.podman}/bin/podman auto-update";
        ExecStartPost = "${pkgs.podman}/bin/podman image prune -f";
      };
    };
    timers.podman-auto-update = {
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnCalendar = "Sun 03:30";
        Persistent = true;
      };
    };
  };
}
