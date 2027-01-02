# This file defines overlays
{
  inputs,
  outputs,
  ...
}: {
  # This one brings our custom packages from the 'pkgs' directory
  additions = final: _prev: import ../pkgs final.pkgs;

  # This one contains whatever you want to overlay
  # You can change versions, add patches, set compilation flags, anything really.
  # https://nixos.wiki/wiki/Overlays
  modifications = final: prev: {
    # example = prev.example.overrideAttrs (oldAttrs: rec {
    # ...
    # });

    # Fixed in aquamarine 0.13: Hyprland couldn't switch resolution, and kept
    # the colours another compositor had left in the GPU. Builds Hyprland
    # locally until nixpkgs catches up
    hyprland =
      if final.lib.versionOlder prev.aquamarine.version "0.13"
      then
        prev.hyprland.override {
          aquamarine = prev.aquamarine.overrideAttrs (old: {
            patches = (old.patches or []) ++ [./patches/aquamarine-modeset.patch];
          });
        }
      else prev.hyprland;
  };

  nur = inputs.nur.overlays.default;
  nix-cachyos-kernel = inputs.nix-cachyos-kernel.overlays.pinned;

  # When applied, the unstable nixpkgs set (declared in the flake inputs) will
  # be accessible through 'pkgs.unstable'
  unstable-packages = final: _prev: {
    unstable = import inputs.nixpkgs-unstable {
      system = final.system;
      config.allowUnfree = true;
    };
  };
}
