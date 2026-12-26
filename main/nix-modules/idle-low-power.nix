# Low-power mode after a stretch without input. The machine stays awake, so
# background services (Home Assistant) keep running.
#
# Only changes the CPU governor/EPP and turns the screen off. Deliberately leaves
# C-states, PCIe ASPM, amdgpu power features, clocks and voltages alone: 9800X3D +
# RX 9060 XT crashes are suspected to come from some power setting, not yet known which.
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.services.idle-low-power;
  unit = "idle-low-power.service";

  # $1 = governor, $2 = EPP (optional). amd_pstate=active only accepts an EPP other
  # than "performance" once the governor is no longer "performance", hence the order
  setCpuPolicy = pkgs.writeShellApplication {
    name = "set-cpu-policy";
    text = ''
      for policy in /sys/devices/system/cpu/cpufreq/policy*; do
        echo "$1" > "$policy/scaling_governor"
        if [ -n "''${2:-}" ] && [ -w "$policy/energy_performance_preference" ]; then
          echo "$2" > "$policy/energy_performance_preference"
        fi
      done
    '';
  };

  enter = pkgs.writeShellApplication {
    name = "idle-low-power-enter";
    runtimeInputs = [pkgs.systemd pkgs.gamemode pkgs.niri];
    text = ''
      # Gamepad input doesn't count as activity
      if [[ "$(gamemoded -s)" == *"is active"* ]]; then
        echo "gamemode is active, staying at full power"
        exit 0
      fi
      systemctl start ${unit}
      ${lib.optionalString cfg.screenOff "niri msg action power-off-monitors"}
    '';
  };

  leave = pkgs.writeShellApplication {
    name = "idle-low-power-leave";
    runtimeInputs = [pkgs.systemd pkgs.niri];
    text = ''
      ${lib.optionalString cfg.screenOff "niri msg action power-on-monitors || true"}
      systemctl stop ${unit}
    '';
  };
in {
  options.services.idle-low-power = {
    enable = lib.mkEnableOption "low-power mode when the niri session is idle";

    user = lib.mkOption {
      type = lib.types.str;
      default = "hedonicadapter";
      description = "User whose niri session is watched for input.";
    };

    timeout = lib.mkOption {
      type = lib.types.ints.positive;
      default = 600;
      description = "Seconds without input before entering low-power mode.";
    };

    screenOff = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Also turn the screen off. Disable if it doesn't come back on input.";
    };
  };

  config = lib.mkIf cfg.enable {
    # Active = low power, stopped = normal
    systemd.services.idle-low-power = {
      description = "Low-power CPU policy while the desktop is idle";
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = "${lib.getExe setCpuPolicy} powersave power";
        ExecStop = "${lib.getExe setCpuPolicy} ${config.powerManagement.cpuFreqGovernor}";
      };
    };

    # Lets the session switch modes without a password; this unit only
    security.polkit.extraConfig = ''
      polkit.addRule(function(action, subject) {
        if (action.id == "org.freedesktop.systemd1.manage-units" &&
            action.lookup("unit") == "${unit}" &&
            subject.user == "${cfg.user}") {
          return polkit.Result.YES;
        }
      });
    '';

    home-manager.users.${cfg.user}.systemd.user.services.idle-low-power-watch = {
      Unit = {
        Description = "Enter low-power mode after ${toString cfg.timeout} s without input";
        PartOf = ["graphical-session.target"];
        After = ["graphical-session.target"];
        # Skip under Hyprland
        ConditionEnvironment = "NIRI_SOCKET";
      };
      Service = {
        # swayidle runs its commands through `sh`
        Environment = ["PATH=${lib.makeBinPath [pkgs.bash]}"];
        ExecStart = "${lib.getExe pkgs.swayidle} -w timeout ${toString cfg.timeout} ${lib.getExe enter} resume ${lib.getExe leave}";
        # Never leave the CPU in low power without a watcher to undo it
        ExecStopPost = "${pkgs.systemd}/bin/systemctl stop ${unit}";
        Restart = "on-failure";
        RestartSec = "10s";
      };
      Install.WantedBy = ["graphical-session.target"];
    };
  };
}
