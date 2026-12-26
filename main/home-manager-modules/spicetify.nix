{
  inputs,
  outputs,
  pkgs,
}: let
  removeHash = hex: builtins.substring 1 (builtins.stringLength hex - 1) hex;
  colorsRGB = builtins.mapAttrs (name: value: removeHash value) outputs.palette;
  # Palette accents are pastel: too faint for text and icons on a light background
  accent = removeHash (
    if outputs.isDarkColor outputs.palette.base00
    then outputs.palette.base0D
    else outputs.darken outputs.palette.base0D 0.35
  );
in {
  stylix.targets.spicetify.enable = false;
  programs.spicetify = let
    spicePkgs = inputs.spicetify-nix.legacyPackages.${pkgs.system};
  in {
    enable = true;
    enabledExtensions = with spicePkgs.extensions; [
      keyboardShortcut
      groupSession
      powerBar
      beautifulLyrics
      skipStats
      songStats
      autoVolume
      adblock
      autoSkipVideo
    ];
    enabledCustomApps = with spicePkgs.apps; [marketplace];
    theme =
      spicePkgs.themes.text
      // {
        # The theme fades the player controls to 25% until hovered
        additionalCss = ''
          .player-controls__buttons,
          .main-nowPlayingBar-extraControls {
            opacity: 1;
          }
        '';
      };
    colorScheme = "custom";

    # Keys the text theme reads; it derives sidebar, player, card and button* from these
    customColorScheme = {
      text = colorsRGB.base07;
      subtext = colorsRGB.base05;
      main = colorsRGB.base00;
      highlight = colorsRGB.base02;
      inherit accent;
      accent-active = accent;
      accent-inactive = colorsRGB.base02;
      banner = accent;
      header = colorsRGB.base05;
      border-active = accent;
      border-inactive = colorsRGB.base03;
      notification = colorsRGB.base0B;
      notification-error = colorsRGB.base08;
      misc = colorsRGB.base00;
    };
  };
}
