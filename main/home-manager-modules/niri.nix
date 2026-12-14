{
  outputs,
  pkgs,
  session,
  ...
}: let
  # Folds new windows into existing columns instead of scrolling sideways
  autotile =
    pkgs.writers.writePython3Bin "niri-autotile" {flakeIgnore = ["E501"];}
    (builtins.readFile ./niri/autotile.py);

  # Run focus action $1; flash edge $2 if focused window didn't change
  focusOrFlash = pkgs.writeShellApplication {
    name = "niri-focus-or-flash";
    runtimeInputs = [pkgs.jq];
    text = ''
      focused() { niri msg -j focused-window | jq -r '.id // "none"'; }
      before=$(focused)
      niri msg action "$1"
      if [ "$before" = "$(focused)" ]; then
        ${session.edgeHitCmd} "$2" >/dev/null 2>&1 &
      fi
    '';
  };

  # $1 = down|up. Window below/above; with none, the next/previous workspace,
  # entered at its near edge (top window going down, bottom going up). Flash
  # that screen edge when there's no workspace further either
  focusWindowOrWorkspace = pkgs.writeShellApplication {
    name = "niri-focus-window-or-workspace";
    runtimeInputs = [pkgs.jq];
    text = ''
      dir=$1
      window() { niri msg -j focused-window | jq -r '.id // "none"'; }
      workspace() { niri msg -j workspaces | jq -r '.[] | select(.is_focused) | .id'; }

      before=$(window)
      niri msg action "focus-window-$dir"
      [ "$before" != "$(window)" ] && exit 0

      ws=$(workspace)
      niri msg action "focus-workspace-$dir"
      if [ "$ws" = "$(workspace)" ]; then
        if [ "$dir" = down ]; then edge=bottom; else edge=top; fi
        ${session.edgeHitCmd} "$edge" >/dev/null 2>&1 &
        exit 0
      fi
      if [ "$dir" = down ]; then niri msg action focus-window-top; else niri msg action focus-window-bottom; fi
    '';
  };

  closeSound = pkgs.writeShellApplication {
    name = "niri-close-sound";
    runtimeInputs = [pkgs.jq];
    text = ''
      niri msg --json event-stream \
        | jq --unbuffered -c 'select(.WindowClosed)' \
        | while read -r _; do ${session.sounds.windowClose} & done
    '';
  };
in {
  home.packages = [
    pkgs.xwayland-satellite
    autotile
  ];

  systemd.user.services.niri-autotile = {
    Unit = {
      Description = "Fold new niri windows into existing columns";
      PartOf = ["graphical-session.target"];
      After = ["graphical-session.target"];
      # Skip under Hyprland
      ConditionEnvironment = "NIRI_SOCKET";
    };
    Service = {
      ExecStart = "${autotile}/bin/niri-autotile";
      Restart = "on-failure";
    };
    Install.WantedBy = ["graphical-session.target"];
  };

  systemd.user.services.niri-close-sound = {
    Unit = {
      Description = "Play a sound when a niri window closes";
      PartOf = ["graphical-session.target"];
      After = ["graphical-session.target"];
      ConditionEnvironment = "NIRI_SOCKET";
    };
    Service = {
      ExecStart = "${closeSound}/bin/niri-close-sound";
      Restart = "on-failure";
    };
    Install.WantedBy = ["graphical-session.target"];
  };

  home.file = {
    ".config/niri/config.kdl".text = import ./niri/config.kdl.nix {
      inherit outputs session;
      inherit (pkgs) lib;
      focusOrFlash = "${focusOrFlash}/bin/niri-focus-or-flash";
      focusWindowOrWorkspace = "${focusWindowOrWorkspace}/bin/niri-focus-window-or-workspace";
    };

    # Nvidia driver doesn't release VRAM back to the pool — niri creeps toward 1 GiB
    # instead of ~100 MiB. GLVidHeapReuseRatio=0 caps the free buffer pool.
    # https://github.com/niri-wm/niri/wiki/Nvidia
    ".nv/nvidia-application-profiles-rc.d/50-limit-free-buffer-pool-in-wayland-compositors.json".source =
      ./niri/nvidia-application-profiles.json;
  };
}
