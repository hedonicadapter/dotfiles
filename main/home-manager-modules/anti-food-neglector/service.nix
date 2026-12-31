# Meal reminders. Clicking one (its default action) growls back
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.services.anti-food-neglector;

  # A real empty stomach: "Stomach Groaning" by UnderASpell, CC0
  # https://freesound.org/people/UnderASpell/sounds/696025/
  growl = ./growl.ogg;

  remind = pkgs.writeShellApplication {
    name = "anti-food-neglector";
    runtimeInputs = [pkgs.libnotify pkgs.pipewire pkgs.coreutils];
    text = ''
      hour=$(date +%-H)
      if ((hour < 10)); then
        meal=Breakfast
      elif ((hour < 16)); then
        meal=Lunch
      else
        meal=Dinner
      fi

      # With an action, notify-send waits until the notification is clicked or
      # gone. The timer can't fire again while this runs, so the expiry has to
      # be shorter than the gap between two meals
      action=$(notify-send -a Stomach -t ${toString (cfg.expireMinutes * 60 * 1000)} \
        --action=default=Growl "$meal time" "Go eat something")

      if [[ $action == default ]]; then
        pw-play ${growl}
      fi
    '';
  };
in {
  options.services.anti-food-neglector = {
    enable = lib.mkEnableOption "meal reminders";

    times = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = ["06:00" "11:00" "18:00"];
      description = "When to remind, as systemd OnCalendar times. Each comes up to 10 minutes late.";
    };

    expireMinutes = lib.mkOption {
      type = lib.types.ints.positive;
      default = 240;
      description = "Minutes before an ignored reminder goes away. Keep it below the shortest gap between `times`.";
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.user.services.anti-food-neglector = {
      Unit.Description = "Remind to eat";
      Service.ExecStart = lib.getExe remind;
    };

    # Not Persistent: a meal missed while the machine was off stays missed
    systemd.user.timers.anti-food-neglector = {
      Unit = {
        Description = "Remind to eat around mealtimes";
        PartOf = ["graphical-session.target"];
      };
      Timer = {
        OnCalendar = cfg.times;
        RandomizedDelaySec = "10m";
      };
      Install.WantedBy = ["graphical-session.target"];
    };
  };
}
