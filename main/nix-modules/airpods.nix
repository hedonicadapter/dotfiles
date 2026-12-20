# Blueman's AutoConnect plugin connected the AirPods every 60 s, taking audio
# from the phone; it's off, and the audio menu connects them on demand.
# Bonded keyboards and mice are unaffected: bluetoothd reconnects those
# itself, which is why they work at the ly prompt before Blueman runs.
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.services.airpods;
in {
  options.services.airpods = {
    address = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "AA:BB:CC:DD:EE:FF";
      description = "AirPods' Bluetooth address; set to turn off Blueman's AutoConnect and add the audio-menu shortcut.";
    };
    connect = lib.mkOption {
      type = lib.types.package;
      readOnly = true;
      description = "`airpods-connect`, for the audio-menu shortcut.";
      default = pkgs.writeShellApplication {
        name = "airpods-connect";
        runtimeInputs = [config.hardware.bluetooth.package pkgs.libnotify pkgs.coreutils];
        text = ''
          if timeout 30 bluetoothctl connect ${lib.escapeShellArg cfg.address} >/dev/null; then
            notify-send -a Bluetooth AirPods "Connected"
          else
            notify-send -a Bluetooth AirPods "Couldn't connect"
            exit 1
          fi
        '';
      };
    };
  };

  config = lib.mkIf (cfg.address != null) {
    # Locked so a plugin-list already in the user's own dconf can't turn
    # AutoConnect back on
    programs.dconf = {
      enable = true;
      profiles.user.databases = [
        {
          settings."org/blueman/general".plugin-list = ["!AutoConnect"];
          locks = ["/org/blueman/general/plugin-list"];
        }
      ];
    };
  };
}
