# FL Studio under Wine, tuned for low audio latency.
#
#   fl-studio-install [installer.exe]  # once: makes the prefix, registers WineASIO, runs the installer
#   fl-studio                          # launch
#
# Audio path: FL Studio → ASIO (WineASIO) → JACK API (PipeWire's libjack) → PipeWire → device.
# In FL Studio: Options → Audio settings → Device: "WineASIO". Buffer length follows the
# PipeWire quantum the launcher requests (FL_STUDIO_QUANTUM, default 64 samples @ 48 kHz = 1.3 ms).
# Crackles/xruns: FL_STUDIO_QUANTUM=128 fl-studio.
{
  config,
  lib,
  pkgs,
  ...
}: let
  # Must be the wine wineasio is built against (wineWow64Packages.stable in nixpkgs):
  # its unix half links against that wine's ntdll.
  wine = pkgs.wineWow64Packages.stable;
  wineasio = pkgs.wineasio;
  # wineasio64.dll is a stub built from wineasio.dll.spec, so once it's in system32 wine
  # looks for its real (unix) half as wineasio.dll.so. Serve it under that name.
  wineasioDlls = pkgs.runCommand "wineasio-dll-path" {} ''
    mkdir -p $out/x86_64-unix
    ln -s ${wineasio}/lib/wine/x86_64-unix/wineasio64.dll.so $out/x86_64-unix/wineasio.dll.so
  '';
  pipewireJack = "${config.services.pipewire.package.jack}/lib";

  env = ''
    export WINEPREFIX="''${FL_STUDIO_PREFIX:-$HOME/.local/share/wineprefixes/fl-studio}"
    # Wine looks in <dir>/x86_64-unix for the unix half of builtin DLLs
    export WINEDLLPATH="${wineasioDlls}''${WINEDLLPATH:+:$WINEDLLPATH}"
    # WineASIO dlopens libjack.so.0 (no RUNPATH); give it PipeWire's, so no JACK server is needed
    export LD_LIBRARY_PATH="${pipewireJack}''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    # Wine debug output costs time on the audio threads
    export WINEDEBUG=-all
    # No .desktop files pointing at the system (32-bit) wine
    export WINEDLLOVERRIDES="winemenubuilder.exe=d''${WINEDLLOVERRIDES:+;$WINEDLLOVERRIDES}"
  '';

  fl-studio-install = pkgs.writeShellApplication {
    name = "fl-studio-install";
    runtimeInputs = [wine pkgs.curl pkgs.coreutils];
    text = ''
      ${env}
      installer="''${1:-}"
      if [ -z "$installer" ]; then
        cache="''${XDG_CACHE_HOME:-$HOME/.cache}/fl-studio"
        mkdir -p "$cache"
        installer="$cache/flstudio_win64_installer.exe"
        echo "Downloading the latest FL Studio installer to $installer"
        curl -fL --retry 3 -o "$installer" https://support.image-line.com/redirect/flstudio_win_installer
      fi

      mkdir -p "$(dirname "$WINEPREFIX")"
      wineboot --init
      wineserver --wait

      # WineASIO: follow PipeWire's buffer size, 2 in / 2 out (fewer ports, less per-cycle work).
      # More channels: wine-fl reg add 'HKCU\Software\Wine\WineASIO' /v "Number of inputs" /t REG_DWORD /d 8 /f
      key='HKCU\Software\Wine\WineASIO'
      wine reg add "$key" /v "Fixed buffersize" /t REG_DWORD /d 1 /f
      wine reg add "$key" /v "Connect to hardware" /t REG_DWORD /d 1 /f
      wine reg add "$key" /v "Autostart server" /t REG_DWORD /d 0 /f
      wine reg add "$key" /v "Number of inputs" /t REG_DWORD /d 2 /f
      wine reg add "$key" /v "Number of outputs" /t REG_DWORD /d 2 /f
      install -m644 ${wineasio}/lib/wine/x86_64-windows/wineasio64.dll "$WINEPREFIX/drive_c/windows/system32/"
      wine regsvr32 wineasio64.dll

      wine "$installer"
      wineserver --wait
      echo "Done. Start with: fl-studio"
    '';
  };

  fl-studio = pkgs.writeShellApplication {
    name = "fl-studio";
    runtimeInputs = [wine pkgs.findutils pkgs.coreutils];
    text = ''
      ${env}
      exe=$(find "$WINEPREFIX/drive_c/Program Files/Image-Line" -maxdepth 2 -name FL64.exe 2>/dev/null | sort -V | tail -n1 || true)
      if [ -z "$exe" ]; then
        echo "FL Studio isn't installed in $WINEPREFIX; run fl-studio-install first." >&2
        exit 1
      fi
      # PipeWire runs the whole graph at this buffer size while FL Studio is open
      export PIPEWIRE_QUANTUM="''${FL_STUDIO_QUANTUM:-64}/48000"
      exec wine "$exe" "$@"
    '';
  };

  wine-fl = pkgs.writeShellApplication {
    # Wine with the FL Studio prefix and WineASIO, e.g. `wine-fl winecfg`, `wine-fl plugin-installer.exe`
    name = "wine-fl";
    runtimeInputs = [wine];
    text = ''
      ${env}
      exec wine "$@"
    '';
  };
in {
  environment.systemPackages = [
    fl-studio
    fl-studio-install
    wine-fl
    (pkgs.makeDesktopItem {
      name = "fl-studio";
      desktopName = "FL Studio";
      exec = "fl-studio";
      categories = ["AudioVideo" "Audio"];
    })
  ];

  # JACK API on PipeWire, for WineASIO
  # (PipeWire's default min-quantum is 32, so FL_STUDIO_QUANTUM can go down to 32)
  services.pipewire.jack.enable = true;

  # Real-time scheduling without rtkit's caps (rtkit limits priority to 20):
  # PipeWire and its JACK clients take SCHED_FIFO 83-88 directly, above threaded IRQs (50).
  # loginLimits also apply to systemd --user, where PipeWire runs.
  users.users.hedonicadapter.extraGroups = ["audio"];
  security.pam.loginLimits = [
    {
      domain = "@audio";
      item = "rtprio";
      type = "-";
      value = "95";
    }
    {
      domain = "@audio";
      item = "memlock";
      type = "-";
      value = "unlimited";
    }
    {
      domain = "@audio";
      item = "nice";
      type = "-";
      value = "-19";
    }
  ];

  # IRQ handlers as threads, so the audio threads above can preempt them.
  # The CachyOS kernel is already PREEMPT (full) at 1000 Hz.
  boot.kernelParams = ["threadirqs"];

  # Wine 11 uses /dev/ntsync for Windows sync primitives (fewer wineserver round trips)
  boot.kernelModules = ["ntsync"];
  services.udev.extraRules = ''
    KERNEL=="ntsync", MODE="0666"
  '';

  # Keep audio pages in RAM
  boot.kernel.sysctl."vm.swappiness" = lib.mkDefault 10;
}
