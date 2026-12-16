# Compositor-agnostic session data, rendered by niri/config.kdl.nix and
# hyprland/hyprland.lua.nix. Fills in defaults so renderers needn't.
{
  lib,
  pkgs,
  # Per-host outputs, from nixos/hosts/<host>/display.nix
  display,
}: {
  # mode/position null: compositor picks (preferred mode, auto placement)
  outputs =
    lib.mapAttrs (_: output:
      {
        mode = null;
        scale = 1;
        position = null;
        vrr = false;
        # niri only
        focusAtStartup = false;
      }
      // output)
    display;

  windowRules = map (rule:
    {
      # "niri" or "hyprland"; null = both
      only = null;
      float = null;
      focus = null;
      center = null;
      stayFocused = null;
      position = null;
      opacity = null;
    }
    // rule
    // {
      match =
        {
          appId = null;
          title = null;
          active = null;
          atStartup = null;
        }
        // rule.match or {};
      exclude = {appId = null;} // rule.exclude or {};
    })
  (import ./window-rules.nix);

  # Shell commands that play feedback sounds
  sounds = let
    play = file: "${pkgs.pipewire}/bin/pw-play --volume=0.5 ${file}";
    oxygen = name: play "${pkgs.kdePackages.oxygen-sounds}/share/sounds/oxygen/stereo/${name}.ogg";
    ocean = name: play "${pkgs.kdePackages.ocean-sound-theme}/share/sounds/ocean/stereo/${name}.oga";
  in {
    windowClose = oxygen "window-close";
    bluetoothConnect = ocean "device-added";
    bluetoothDisconnect = ocean "device-removed";
    # Charybdis GAME layer on/off, played by ags/keyboard.ts
    keyboardModeOn = ocean "service-login";
    keyboardModeOff = ocean "service-logout";
  };

  animations = import ./animations.nix;

  # Inset of the AGS bar and frame from the screen edge. Also niri struts and
  # Hyprland outer gaps on the other sides, so windows sit as far inside the
  # frame as they sit below the bar
  screenGap = 20;
  # Between windows, and between windows and the frame
  windowGap = 16;
  # Between the bar and the windows below it (niri: negative top strut)
  barSpacing = -4;
  # Window borders
  borderWidth = 1;

  # Directional focus has nowhere to go; append left/right/top/bottom.
  # Flashes that screen edge (ags/widget/Outline.tsx)
  edgeHitCmd = "ags request edge";

  workspaceBinds = map (bind:
    {
      mods = ["Mod"];
      only = null;
    }
    // bind)
  (import ./workspace-binds.nix);

  launcherBinds = map (bind:
    {
      mods = ["Mod"];
      locked = false;
    }
    // removeAttrs bind ["app"]
    // lib.optionalAttrs (bind.app or false) {
      cmd = "${lib.getExe pkgs.wm} launch ${lib.escapeShellArg bind.cmd}";
    })
  (import ./launcher-binds.nix);
}
