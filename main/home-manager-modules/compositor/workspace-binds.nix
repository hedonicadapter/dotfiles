# Window-or-workspace binds, along the axis each compositor's workspaces slide
# on: J/K on niri (vertical), H/L on Hyprland (horizontal). Each maps `action`
# to its own commands (niri/config.kdl.nix, hyprland/hyprland.lua.nix).
# Down/right = next workspace, up/left = previous; no wrapping.
# Mod is Super. only: "niri" or "hyprland"; null = both.
#
# Where Hyprland falls short of niri (its Lua API doesn't document window
# position or monitor, and hyprsplit only has numbered per-monitor workspaces):
# - H/L into another workspace lands on its last focused window, not the
#   near-edge one: stepping focus there could cross to another monitor unseen.
# - Shift+H/L decides "window in the way?" by focusing that way and back, so a
#   window on a monitor beside it counts, and the window moves to that monitor.
# - Reordering workspaces has no hyprsplit equivalent.
[
  # Window below/above; with none there, the next/previous workspace.
  # niri lands on that workspace's top window going down, bottom window going up
  {
    key = "J";
    desc = "Focus window or workspace down";
    action = "focusWindowOrWorkspaceDown";
    only = "niri";
  }
  {
    key = "K";
    desc = "Focus window or workspace up";
    action = "focusWindowOrWorkspaceUp";
    only = "niri";
  }

  # Move the window down/up; at the edge it goes to the next/previous workspace
  {
    mods = ["Mod" "Shift"];
    key = "J";
    desc = "Move window down or to workspace down";
    action = "moveWindowOrToWorkspaceDown";
    only = "niri";
  }
  {
    mods = ["Mod" "Shift"];
    key = "K";
    desc = "Move window up or to workspace up";
    action = "moveWindowOrToWorkspaceUp";
    only = "niri";
  }

  # The same, sideways
  {
    key = "L";
    desc = "Focus window or workspace right";
    action = "focusWindowOrWorkspaceRight";
    only = "hyprland";
  }
  {
    key = "H";
    desc = "Focus window or workspace left";
    action = "focusWindowOrWorkspaceLeft";
    only = "hyprland";
  }
  {
    mods = ["Mod" "Shift"];
    key = "L";
    desc = "Move window right or to workspace right";
    action = "moveWindowOrToWorkspaceRight";
    only = "hyprland";
  }
  {
    mods = ["Mod" "Shift"];
    key = "H";
    desc = "Move window left or to workspace left";
    action = "moveWindowOrToWorkspaceLeft";
    only = "hyprland";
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
