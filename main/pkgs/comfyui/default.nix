# ComfyUI on AMD via ROCm PyTorch wheels.
# Upstream checkout + venv live in $COMFYUI_DIR (default ~/.local/share/comfyui),
# bootstrapped on first run; FHS env lets pip wheels find their libraries.
{
  lib,
  buildFHSEnv,
  writeShellScript,
}: let
  run = writeShellScript "comfyui-run" (builtins.readFile ./comfyui.sh);
in
  buildFHSEnv {
    name = "comfyui";
    # bwrap fails when cwd is outside the sandbox (e.g. /etc/nixos)
    chdirToPwd = false;
    targetPkgs = pkgs:
      with pkgs; [
        python312
        uv
        git
        curl
        coreutils
        gnugrep
        gawk
        findutils
        # Wheel runtime deps
        stdenv.cc.cc.lib
        zlib
        glib
        libGL
        libdrm
        numactl
        zstd
        elfutils
      ];
    runScript = run;
    meta = {
      description = "ComfyUI with ROCm PyTorch, bootstrapped into a user venv";
      platforms = lib.platforms.linux;
      mainProgram = "comfyui";
    };
  }
