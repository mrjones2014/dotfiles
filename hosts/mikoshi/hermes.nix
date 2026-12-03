# Hermes Agent (https://hermes-agent.nousresearch.com) with Privatemode AI as
# the only model provider. Two podman containers on a dedicated network:
#
#   hermes             the agent: gateway + API server (8642) + dashboard (9119)
#   privatemode-proxy  Privatemode's local encryption proxy; holds the API key,
#                      publishes no ports, reachable only from the hermes network
{
  config,
  lib,
  pkgs,
  ...
}:
let
  # Pinned by version; bump by hand when needed
  hermesImage = "docker.io/nousresearch/hermes-agent:v0.23.6";
  proxyImage = "ghcr.io/edgelesssys/privatemode/privatemode-proxy:v1.66.0";

  network = "hermes";
  bridge = "hermes0";
  subnet = "10.89.42.0/24";
  gateway = "10.89.42.1";

  # Loopback-only host ports, proxied by nginx.
  dashboardPort = 29119;
  apiPort = 28642;

  stateDir = "/var/lib/hermes";
  proxyStateDir = "/var/lib/privatemode-proxy";

  # Container UID/GID 0..65535 map to this host range, so root inside the
  # Hermes container is an unprivileged UID on the host.
  idBase = 5000000;

  # TCP ports on this host that the containers on the hermes network may
  # reach. Everything else on the host and the LAN is dropped. Only services
  # listening on a non-loopback address are reachable at all, and 443 would
  # open every *.mjones.network vhost at once.
  hermesAllowedHostPorts = [ ];

  podman = lib.getExe config.virtualisation.podman.package;
  podmanDnsPort = config.virtualisation.containers.containersConf.settings.network.dns_bind_port;

  # Keys owned by Nix. They are merged over the mutable config.yaml on every
  # start and win over whatever Hermes or the app wrote; all other keys are
  # left alone. Lists are replaced, not appended.
  nixOwnedConfig = pkgs.writeText "hermes-config.json" (
    builtins.toJSON {
      model = {
        provider = "custom";
        base_url = "http://privatemode-proxy:8080/v1";
        default = "glm-5.3";
      };
      # glm-5.3 has a 1M context; without a cap compression starts at ~500k.
      compression.threshold_tokens = 120000;
      # Summaries must not leave Privatemode.
      auxiliary.compression.provider = "main";
      # No speech: the default TTS provider ("edge") sends reply text to
      # Microsoft.
      stt.enabled = false;
      voice.auto_tts = false;
      agent.disabled_toolsets = [ "tts" ];
      # Web tools stay on the default keyless backends: search queries and
      # fetched URLs go to third-party search vendors.
      dashboard = {
        public_url = "https://hermes.mjones.network";
        # nginx reaches the published port through the bridge gateway.
        trusted_proxies = [ gateway ];
      };
      mcp_servers.lunchmoney = {
        command = "npx";
        args = [
          "-y"
          "@akutishevsky/lunchmoney-mcp@4.0.1"
        ];
        env.LUNCHMONEY_API_TOKEN = "\${LUNCHMONEY_API_TOKEN}";
        # Ask before every call; answer "Always" once per tool.
        trust = "untrusted";
        # remove this if I decide I want it to have write tools
        tools.include = [ "get_*" ];
      };
    }
  );

  firewallStop = ''
    iptables -D INPUT -i ${bridge} -j hermes-input 2>/dev/null || true
    iptables -F hermes-input 2>/dev/null || true
    iptables -X hermes-input 2>/dev/null || true
    iptables -D FORWARD -s ${subnet} -j hermes-forward 2>/dev/null || true
    iptables -F hermes-forward 2>/dev/null || true
    iptables -X hermes-forward 2>/dev/null || true
  '';

  firewallStart = ''
    # Containers -> this host: replies, podman DNS and the allowlist only.
    iptables -N hermes-input
    iptables -A hermes-input -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
    iptables -A hermes-input -p udp --dport ${toString podmanDnsPort} -j ACCEPT
    iptables -A hermes-input -p tcp --dport ${toString podmanDnsPort} -j ACCEPT
    ${lib.concatMapStrings (port: ''
      iptables -A hermes-input -p tcp --dport ${toString port} -j ACCEPT
    '') hermesAllowedHostPorts}
    iptables -A hermes-input -j DROP
    iptables -I INPUT 1 -i ${bridge} -j hermes-input

    # Containers -> elsewhere: internet yes, private ranges (LAN, other
    # podman networks, VPN namespaces) no.
    iptables -N hermes-forward
    iptables -A hermes-forward -d ${subnet} -j RETURN
    iptables -A hermes-forward -m conntrack --ctstate ESTABLISHED,RELATED -j RETURN
    iptables -A hermes-forward -d 10.0.0.0/8 -j DROP
    iptables -A hermes-forward -d 172.16.0.0/12 -j DROP
    iptables -A hermes-forward -d 192.168.0.0/16 -j DROP
    iptables -A hermes-forward -d 169.254.0.0/16 -j DROP
    iptables -A hermes-forward -d 100.64.0.0/10 -j DROP
    iptables -I FORWARD 1 -s ${subnet} -j hermes-forward
  '';
in
{
  # Raw Privatemode API key on a single line. Only the proxy reads it.
  age.secrets.privatemode-ai-token.rekeyFile = ../../secrets/privatemode-ai-token.age;
  #
  # Env file for the Hermes container:
  #   API_SERVER_KEY=<long random key; the app pairs with it>
  #   HERMES_DASHBOARD_BASIC_AUTH_USERNAME=<dashboard / Bot Mode login>
  #   HERMES_DASHBOARD_BASIC_AUTH_PASSWORD=<...>
  #   HERMES_DASHBOARD_BASIC_AUTH_SECRET=<long random key; keeps sessions across restarts>
  #   LUNCHMONEY_API_TOKEN=<Lunch Money access token, for the lunchmoney MCP server>
  age.secrets.hermes-env.rekeyFile = ../../secrets/hermes-env.age;

  dotfiles.nginx.subdomains = {
    # Web dashboard, and the backend the app links for Bot Mode.
    hermes = {
      port = dashboardPort;
      allowLargeUploads = true;
      healthPath = "/api/status";
    };
    # Gateway API server; the app pairs with this one.
    hermes-api = {
      port = apiPort;
      allowLargeUploads = true;
      healthPath = "/health";
    };
  };

  networking.firewall = {
    extraCommands = firewallStop + firewallStart;
    extraStopCommands = firewallStop;
  };

  systemd.tmpfiles.rules = [
    "d ${proxyStateDir} 0700 root root -"
  ];

  systemd.services = {
    podman-network-hermes = {
      description = "Podman network for Hermes and the Privatemode proxy";
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };
      script = ''
        ${podman} network exists ${network} || ${podman} network create \
          --subnet ${subnet} \
          --gateway ${gateway} \
          --interface-name ${bridge} \
          ${network}
      '';
    };

    podman-privatemode-proxy = {
      after = [ "podman-network-hermes.service" ];
      requires = [ "podman-network-hermes.service" ];
    };

    podman-hermes = {
      after = [ "podman-network-hermes.service" ];
      requires = [ "podman-network-hermes.service" ];
      # Not created through tmpfiles: the image re-owns the directory to its
      # own (mapped) user, and tmpfiles would take it back on every switch.
      preStart = ''
        mkdir -p ${stateDir}
        if [ "$(stat -c %u ${stateDir})" = 0 ]; then
          chown ${toString idBase}:${toString idBase} ${stateDir}
        fi

        cfg=${stateDir}/config.yaml
        # The agent owns this directory; never follow a link it left behind.
        if [ -L "$cfg" ] || { [ -e "$cfg" ] && [ ! -f "$cfg" ]; }; then
          rm -rf "$cfg"
        fi
        tmp=$(mktemp ${stateDir}/config.yaml.XXXXXX)
        if [ -s "$cfg" ]; then
          ${pkgs.jaq}/bin/jaq --from yaml --to yaml --slurpfile nix ${nixOwnedConfig} '. * $nix[0]' "$cfg" > "$tmp"
          chown --reference="$cfg" "$tmp"
        else
          ${pkgs.jaq}/bin/jaq -n --to yaml --slurpfile nix ${nixOwnedConfig} '$nix[0]' > "$tmp"
          chown ${toString idBase}:${toString idBase} "$tmp"
        fi
        chmod 640 "$tmp"
        mv -f "$tmp" "$cfg"
      '';
    };
  };

  virtualisation.oci-containers.containers = {
    privatemode-proxy = {
      image = proxyImage;
      autoStart = true;
      # No `ports`: nothing outside the hermes network can reach the proxy.
      cmd = [
        "--api-key=@/run/secrets/privatemode-api-key"
        # Use the key above for every request, so clients need none.
        "--api-key-fallback=always"
        "--workspace=/app/privatemode-proxy"
      ];
      volumes = [
        "${config.age.secrets.privatemode-ai-token.path}:/run/secrets/privatemode-api-key:ro"
        "${proxyStateDir}:/app/privatemode-proxy"
      ];
      extraOptions = [
        "--network=${network}"
        "--cap-drop=ALL"
        "--security-opt=no-new-privileges"
        "--read-only"
        "--memory=512m"
      ];
    };

    hermes = {
      image = hermesImage;
      autoStart = true;
      dependsOn = [ "privatemode-proxy" ];
      cmd = [
        "gateway"
        "run"
      ];
      ports = [
        "127.0.0.1:${toString dashboardPort}:9119"
        "127.0.0.1:${toString apiPort}:8642"
      ];
      volumes = [ "${stateDir}:/opt/data" ];
      environment = {
        HERMES_DASHBOARD = "1";
        API_SERVER_ENABLED = "true";
        # Inside the container; the host only publishes it on loopback.
        API_SERVER_HOST = "0.0.0.0";
      };
      environmentFiles = [ config.age.secrets.hermes-env.path ];
      extraOptions = [
        "--network=${network}"
        "--uidmap=0:${toString idBase}:65536"
        "--gidmap=0:${toString idBase}:65536"
        "--security-opt=no-new-privileges"
        "--pids-limit=2048"
        # Placeholders; tune to the host.
        "--memory=8g"
        "--cpus=4"
      ];
    };
  };
}
