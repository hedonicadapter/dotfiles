# Thread and Matter for Home Assistant, over a Home Assistant Connect ZBT-2:
#   Matter device <-Thread-> ZBT-2 <- otbr-agent <- matter-server <- Home Assistant
#
# The stick ships with Zigbee firmware; run `sudo zbt2-flash-thread` once.
# In Home Assistant: OpenThread Border Router at http://127.0.0.1:8081,
# Matter at ws://127.0.0.1:5580/ws.
# The Thread network and pairings live in /var/lib/thread and
# /var/lib/matter-server: back both up, losing them means pairing everything again.
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.services.thread-matter;
  device = "/dev/zbt2";
  thread = "wpan0";

  # Thread and Zigbee are separate firmwares, the stick runs one at a time
  firmware = {
    url = "https://github.com/NabuCasa/silabs-firmware-builder/releases/download/v2026.02.23/zbt2_openthread_rcp_2.7.2.0_GitHub-fb0446f53_gsdk_2025.6.2.gbl";
    sha256 = "431500fd4399a45c8a7910262762562fa13ae02fe18b546531a3c2d14fc39d96";
  };

  flash = pkgs.writeShellApplication {
    name = "zbt2-flash-thread";
    runtimeInputs = [pkgs.coreutils pkgs.curl pkgs.systemd pkgs.python3Packages.universal-silabs-flasher];
    text = ''
      [ "$(id -u)" = 0 ] || { echo "Run with sudo" >&2; exit 1; }
      [ -e ${device} ] || { echo "ZBT-2 not found at ${device}, is it plugged in?" >&2; exit 1; }

      tmp=$(mktemp -d)
      # otbr-agent holds the serial port
      trap 'rm -rf "$tmp"; systemctl start --no-block otbr-agent.service' EXIT
      curl -fL --retry 3 -o "$tmp/fw.gbl" ${lib.escapeShellArg firmware.url}
      echo "${firmware.sha256}  $tmp/fw.gbl" | sha256sum -c -

      systemctl stop otbr-agent.service
      universal-silabs-flasher --device "$(readlink -f ${device})" flash --profile zbt2 --firmware "$tmp/fw.gbl"
    '';
  };
in {
  options.services.thread-matter = {
    enable = lib.mkEnableOption "Thread border router and Matter server on a ZBT-2";

    backboneInterface = lib.mkOption {
      type = lib.types.str;
      example = "wlp5s0";
      description = "Interface to the home network, which phones reach Thread devices through.";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [flash];

    # Fixed name, so the serial number needn't be in the config
    services.udev.extraRules = ''
      SUBSYSTEM=="tty", ATTRS{idVendor}=="303a", ATTRS{product}=="*ZBT-2*", SYMLINK+="zbt2"
    '';

    services.openthread-border-router = {
      enable = true;
      backboneInterfaces = [cfg.backboneInterface];
      interfaceName = thread;
      # Same values Home Assistant uses for this stick
      radio = {
        inherit device;
        baudRate = 460800;
        flowControl = true;
      };
    };

    services.matter-server.enable = true;

    # otbr-agent configures it
    networking.networkmanager.unmanaged = ["interface-name:${thread}"];
    # Devices register themselves and push state updates on various UDP ports
    networking.firewall.interfaces.${thread}.allowedUDPPortRanges = [
      {
        from = 1;
        to = 65535;
      }
    ];
  };
}
