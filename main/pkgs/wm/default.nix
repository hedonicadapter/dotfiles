# `wm`: output queries and mode changes for scripts, on niri or Hyprland
{
  lib,
  writeShellApplication,
  jq,
  socat,
  niri,
  hyprland,
}:
writeShellApplication {
  name = "wm";
  runtimeInputs = [jq socat niri hyprland];
  text = builtins.readFile ./wm.sh;
  meta.platforms = lib.platforms.linux;
}
