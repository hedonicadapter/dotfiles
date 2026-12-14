# Relative workspace binds for niri and Hyprland: the same keys on both, each
# compositor maps `action` to its own command (niri/config.kdl.nix,
# hyprland/hyprland.lua.nix). Down = next workspace, up = previous; neither wraps.
# Mod is Super. only: "niri" or "hyprland"; null = both.
[
  {
    key = "J";
    desc = "Focus workspace down";
    action = "focusWorkspaceDown";
  }
  {
    key = "K";
    desc = "Focus workspace up";
    action = "focusWorkspaceUp";
  }

  # Like Mod+Shift+<number>: the window goes, focus follows
  {
    mods = ["Mod" "Shift"];
    key = "J";
    desc = "Move window to workspace down";
    action = "moveWindowToWorkspaceDown";
  }
  {
    mods = ["Mod" "Shift"];
    key = "K";
    desc = "Move window to workspace up";
    action = "moveWindowToWorkspaceUp";
  }

  # Reorders the workspace itself; hyprsplit's numbered workspaces can't
  {
    mods = ["Mod" "Ctrl" "Shift"];
    key = "J";
    desc = "Move workspace down";
    action = "moveWorkspaceDown";
    only = "niri";
  }
  {
    mods = ["Mod" "Ctrl" "Shift"];
    key = "K";
    desc = "Move workspace up";
    action = "moveWorkspaceUp";
    only = "niri";
  }
]
