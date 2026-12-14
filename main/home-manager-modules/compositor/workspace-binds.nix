# Vertical window/workspace binds for niri and Hyprland: the same keys on both,
# each compositor maps `action` to its own commands (niri/config.kdl.nix,
# hyprland/hyprland.lua.nix). Down = next workspace, up = previous; no wrapping.
# Mod is Super. only: "niri" or "hyprland"; null = both.
#
# Where Hyprland falls short of niri (its Lua API doesn't document window
# position or monitor, and hyprsplit only has numbered per-monitor workspaces):
# - J/K into another workspace lands on its last focused window, not the
#   near-edge one: stepping focus there could cross to another monitor unseen.
# - Shift+J/K decides "window in the way?" by focusing that way and back, so a
#   window on a monitor above/below counts, and the window moves to that monitor.
# - Ctrl+Shift+J/K (reorder workspaces) has no hyprsplit equivalent.
[
  # Window below/above; with none there, the next/previous workspace.
  # niri lands on that workspace's top window going down, bottom window going up
  {
    key = "J";
    desc = "Focus window or workspace down";
    action = "focusWindowOrWorkspaceDown";
  }
  {
    key = "K";
    desc = "Focus window or workspace up";
    action = "focusWindowOrWorkspaceUp";
  }

  # Move the window down/up; at the edge it goes to the next/previous workspace
  {
    mods = ["Mod" "Shift"];
    key = "J";
    desc = "Move window down or to workspace down";
    action = "moveWindowOrToWorkspaceDown";
  }
  {
    mods = ["Mod" "Shift"];
    key = "K";
    desc = "Move window up or to workspace up";
    action = "moveWindowOrToWorkspaceUp";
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
