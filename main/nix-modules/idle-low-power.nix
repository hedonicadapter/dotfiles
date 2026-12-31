# Low-power mode after a stretch without input. The machine stays awake, so
# background services (Home Assistant) keep running.
#
# Only changes the CPU governor/EPP, pauses desktop decoration (cfg.pause) and
# turns the screen off. Deliberately leaves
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

  # SIGSTOP rather than stopping the units: the wallpaper's last frame and the
  # current gamma stay up, and it all carries on where it was. A unit stopped or
  # restarted while paused still exits: systemd follows SIGTERM with SIGCONT.
  # One call per unit, so a missing or inactive one doesn't affect the others
  signalPaused = signal:
    lib.concatMapStringsSep "\n" (
      u: "systemctl --user kill --kill-whom=all --signal=${signal} ${lib.escapeShellArg u} || true"
    )
    cfg.pause;

  enter = pkgs.writeShellApplication {
    name = "idle-low-power-enter";
    runtimeInputs = [pkgs.systemd pkgs.gamemode pkgs.niri];
    text = ''
      # Gamepad input doesn't count as activity. By hand it's on purpose
      if [[ "''${1:-}" != --manual && "$(gamemoded -s)" == *"is active"* ]]; then
        echo "gamemode is active, staying at full power"
        exit 0
      fi
      systemctl start ${unit}
      ${signalPaused "SIGSTOP"}
      ${lib.optionalString cfg.screenOff "niri msg action power-off-monitors || true"}
    '';
  };

  leave = pkgs.writeShellApplication {
    name = "idle-low-power-leave";
    runtimeInputs = [pkgs.systemd pkgs.niri];
    text = ''
      ${signalPaused "SIGCONT"}
      ${lib.optionalString cfg.screenOff "niri msg action power-on-monitors || true"}
      systemctl stop ${unit}
    '';
  };
  # Turned on by hand it ignores input, and lasts until toggled off or until
  # the first input after a full timeout away (swayidle's resume)
  toggle = pkgs.writeShellApplication {
    name = "idle-low-power-toggle";
    runtimeInputs = [pkgs.systemd pkgs.libnotify];
    text = ''
      if systemctl is-active --quiet ${unit}; then
        ${lib.getExe leave}
        notify-send -a "Idle mode" "Idle mode" "Off" || true
      else
        ${lib.getExe enter} --manual
        notify-send -a "Idle mode" "Idle mode" "On" || true
      fi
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

    pause = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "anti-sleep-neglector-wallpaper.service" # mpvpaper loops videos and GIFs
        "anti-sleep-neglector-lifx.service" # polls the bulbs every few seconds
      ];
      description = ''
        User services frozen while in low-power mode. Not for services that
        listen to the compositor or D-Bus: events would pile up.
      '';
    };

    toggle = lib.mkOption {
      type = lib.types.package;
      readOnly = true;
      default = toggle;
      description = "`idle-low-power-toggle`, for the power-menu shortcut.";
    };

    screenOff = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Also turn the screen off. Disable if it doesn't come back on input.";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [toggle];

    # Active = low power, stopped = normal
    systemd.services.idle-low-power = {
      description = "Low-power CPU policy while the desktop is idle";
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        # /run/idle-low-power exists while active; the AGS bar shows IDLE from it
        RuntimeDirectory = "idle-low-power";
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
        # Never stay in low power without a watcher to undo it
        ExecStopPost = lib.getExe leave;
        Restart = "on-failure";
        RestartSec = "10s";
      };
      Install.WantedBy = ["graphical-session.target"];
    };
  };
}
