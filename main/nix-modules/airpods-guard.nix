# Keep AirPods blocked in BlueZ so they don't auto-connect and take audio
# from the phone. Untrusting isn't enough: a paired device can still connect
# in; a blocked one can't. `airpods connect` (audio menu) unblocks and
# connects; the guard blocks them again as soon as they disconnect, and cuts
# off any connection that didn't come from `airpods connect`.
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.services.airpods-guard;

  airpods = pkgs.writeShellApplication {
    name = "airpods";
    runtimeInputs = [config.hardware.bluetooth.package pkgs.glib pkgs.libnotify pkgs.coreutils pkgs.gnugrep];
    text = ''
      pattern=${lib.escapeShellArg cfg.namePattern}

      # Addresses of paired devices whose name matches, e.g. from
      # "Device AA:BB:CC:DD:EE:FF AirPods Pro"
      macs() {
        bluetoothctl devices Paired | grep -iE "^Device ([0-9A-F]{2}:){5}[0-9A-F]{2} .*($pattern)" | cut -d' ' -f2 || true
      }

      # Logs to the journal when run by the service
      block() {
        local out
        if out=$(bluetoothctl block "$1" 2>&1); then
          echo "blocked $1"
        else
          echo "failed to block $1: $out" >&2
        fi
      }

      block_all() {
        local found mac
        found=$(macs)
        [[ -n $found ]] || echo "no paired device matches '$pattern'"
        for mac in $found; do block "$mac"; done
      }

      notify() {
        notify-send -a Bluetooth "AirPods" "$1" 2>/dev/null || echo "$1"
      }

      case ''${1:-} in
        block)
          block_all
          ;;

        connect)
          mapfile -t found < <(macs)
          if (( ''${#found[@]} == 0 )); then
            notify "No paired device matches '$pattern'"
            exit 1
          fi
          # One at a time, so only the pair that connects is left unblocked
          for mac in "''${found[@]}"; do
            bluetoothctl unblock "$mac" >/dev/null
            if timeout 30 bluetoothctl connect "$mac" >/dev/null; then
              notify "Connected; blocked again when they disconnect"
              exit 0
            fi
            # In the case or out of range: don't leave them open
            bluetoothctl block "$mac" >/dev/null || true
          done
          notify "Couldn't connect; still blocked"
          exit 1
          ;;

        guard)
          # Controller registers shortly after bluetooth.service starts
          for _ in $(seq 20); do
            [[ $(bluetoothctl list) == *Controller* ]] && break
            sleep 0.5
          done
          block_all

          # Devices unblocked while the guard watched (by `airpods connect`);
          # any other connection of a matching device is cut off
          declare -A unblocked=()

          # Lines look like
          # /org/bluez/hci0/dev_AA_BB_CC_DD_EE_FF: org.freedesktop.DBus.Properties.PropertiesChanged ('org.bluez.Device1', {'Connected': <false>}, @as [])
          gdbus monitor --system --dest org.bluez | while IFS= read -r line; do
            [[ $line == *"'org.bluez.Device1'"* ]] || continue
            path=''${line%%:*}
            dev=''${path##*/dev_}
            mac=''${dev//_/:}
            case $line in
              *"'Blocked': <false>"*) state=unblocked ;;
              *"'Blocked': <true>"*) state=blocked ;;
              *"'Connected': <false>"*) state=disconnected ;;
              *"'Connected': <true>"*) state=connected ;;
              *) continue ;;
            esac
            # Not `macs | grep -q`: under pipefail, grep quitting early can
            # fail the pipeline and skip a match
            [[ $'\n'"$(macs)"$'\n' == *$'\n'"$mac"$'\n'* ]] || continue
            echo "$mac $state"

            case $state in
              unblocked) unblocked[$mac]=1 ;;
              blocked) unset "unblocked[$mac]" ;;
              disconnected) block "$mac" ;;
              connected)
                if [[ -z ''${unblocked[$mac]:-} ]]; then
                  echo "$mac connected without airpods connect"
                  block "$mac"
                fi
                ;;
            esac
          done
          ;;

        *)
          echo "usage: airpods block|connect|guard" >&2
          exit 2
          ;;
      esac
    '';
  };
in {
  options.services.airpods-guard = {
    enable = lib.mkEnableOption "keeping AirPods blocked except when connected with `airpods connect`";
    namePattern = lib.mkOption {
      type = lib.types.str;
      default = "airpods";
      description = "Case-insensitive extended regex matched against paired devices' names (as `bluetoothctl devices` shows them).";
    };
    package = lib.mkOption {
      type = lib.types.package;
      readOnly = true;
      default = airpods;
      description = "The `airpods` script, for keybinds.";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [airpods];

    # Blueman's AutoConnect plugin connects every device on its list every
    # 60 s, from the desktop's side, which the block doesn't stop. Locked so
    # a plugin-list already in the user's own dconf can't turn it back on.
    programs.dconf = {
      enable = true;
      profiles.user.databases = [
        {
          settings."org/blueman/general".plugin-list = ["!AutoConnect"];
          locks = ["/org/blueman/general/plugin-list"];
        }
      ];
    };

    systemd.services.airpods-guard = {
      description = "Keep AirPods blocked except when connected on purpose";
      after = ["bluetooth.service"];
      bindsTo = ["bluetooth.service"];
      # multi-user.target too, so switching to a new generation starts it
      # instead of waiting for bluetooth.service to start again
      wantedBy = ["bluetooth.service" "multi-user.target"];
      serviceConfig = {
        ExecStart = "${lib.getExe airpods} guard";
        # gdbus exits if the system bus goes away
        Restart = "always";
        RestartSec = 5;
      };
    };
  };
}
