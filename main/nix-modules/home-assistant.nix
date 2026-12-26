# Home Assistant in Docker, on http://<host>:8123. Its own settings, users and
# history live in dataDir, not in this repo: back that directory up.
{
  config,
  lib,
  ...
}: let
  cfg = config.services.home-assistant-docker;
  port = 8123;
in {
  options.services.home-assistant-docker = {
    enable = lib.mkEnableOption "Home Assistant in Docker";

    version = lib.mkOption {
      type = lib.types.str;
      # Pinned: autoUpgrade doesn't move it. Read the release notes before bumping
      default = "2026.12.3";
      description = "Home Assistant image tag.";
    };

    dataDir = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/home-assistant";
      description = "Host directory mounted as /config.";
    };
  };

  config = lib.mkIf cfg.enable {
    virtualisation.oci-containers = {
      backend = "docker";
      containers.home-assistant = {
        image = "ghcr.io/home-assistant/home-assistant:${cfg.version}";
        volumes = ["${cfg.dataDir}:/config"];
        environment.TZ = config.time.timeZone;
        # Device discovery needs the real network, not Docker's bridge
        extraOptions = ["--network=host"];
      };
    };

    # Holds login tokens and integration credentials
    systemd.tmpfiles.rules = ["d ${cfg.dataDir} 0700 root root -"];

    # Reachable from phones and other machines on the network
    networking.firewall.allowedTCPPorts = [port];
  };
}
