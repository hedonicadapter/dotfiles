{
  pkgs,
  lib,
  osConfig,
  outputs,
  ...
}: let
  mkMenu = import ./mkMenu.nix {inherit pkgs lib outputs;};

  # Opens the app's window on the workspace focused when it was picked, even
  # if focus moves on while it starts (pkgs/wm)
  launch = cmd: "${lib.getExe pkgs.wm} launch ${lib.escapeShellArg cmd}";

  airpods = osConfig.services.airpods;
  idleMode = osConfig.services.idle-low-power;

  canSuspend = (osConfig.systemd.sleep.settings.Sleep.AllowSuspend or "yes") != "no";

  terminal = "kitty";
  music = "spotify";
  mail = "xdg-open https://mail.google.com";
  browser = "zen-beta";
  fileManager = "nautilus";
  appQuery = ''${lib.getExe pkgs.wm} launch "$(tofi-run)"'';
  homeManagerQuery = "home-manager-options.extranix.com";
  clipboardHistoryQuery = "cliphist list | tofi | cliphist decode | wl-copy";

  # rofimoji in tofi: types the pick into the focused window and leaves it on
  # the clipboard, for apps that drop typed emoji
  characterPicker = args:
    lib.escapeShellArgs ([
        "rofimoji"
        "--selector"
        "tofi"
        "--selector-args"
        (lib.escapeShellArgs [
          # By name: tofi.nix sets a font file, which has no fallback, so
          # every emoji was an empty box
          "--font=Mx437 DOS/V re. JPN30"
          # rofimoji asks for fuzzy, where "fire" finds the flag of Ireland
          "--fuzzy-match=false"
          "--num-results=10"
          "--width=40%"
          "--height=38%"
          "--margin-left=30%"
          "--margin-top=31%"
        ])
        "--skin-tone" # otherwise a second menu for every hand and person
        "neutral"
        "--action"
        "copy"
        "type"
      ]
      ++ args);

  # Restart the desktop's own services: the bar, the circadian chain
  # (period times, then brightness and the wallpaper, which Require it), the
  # colour temperature and the niri helpers. Units not installed on this
  # machine are skipped; ones whose Condition fails (niri-only units under
  # Hyprland) are skipped by systemd.
  reloadDesktop = pkgs.writeShellApplication {
    name = "reload-desktop";
    runtimeInputs = [pkgs.systemd pkgs.coreutils pkgs.libnotify];
    text = ''
      wanted=(
        ags.service
        anti-sleep-neglector.service
        anti-sleep-neglector-monitor.service
        anti-sleep-neglector-wallpaper.service
        sunsetr.service
        anti-sleep-neglector-lifx.service
        niri-autotile.service
        niri-close-sound.service
        bluetooth-sounds.service
        hintsd.service
      )
      mapfile -t units < <(systemctl --user list-unit-files --plain --no-legend "''${wanted[@]}" | cut -d' ' -f1)
      (( ''${#units[@]} )) || exit 0

      # Units that restarted too often refuse to start until this clears
      systemctl --user reset-failed "''${units[@]}" 2>/dev/null || true

      if ! systemctl --user restart "''${units[@]}"; then
        failed=$(systemctl --user list-units --state=failed --plain --no-legend "''${units[@]}" | cut -d' ' -f1 | tr '\n' ' ')
        notify-send -u critical "Reload desktop" "Failed: ''${failed:-see journalctl --user}"
      fi
    '';
  };

  # Flip output between highest refresh @1x and highest resolution @1.5x
  hdmiModeToggle = pkgs.writeShellApplication {
    name = "output-mode-toggle";
    runtimeInputs = [pkgs.jq pkgs.wm];
    text = ''
      output=''${1:-HDMI-A-1}

      target=$(wm outputs | jq -er --arg o "$output" '
        (map(select(.name == $o)) | first // error("no output \($o)")) as $out
        | ($out.modes | to_entries) as $m
        | ($m | max_by([.value.refresh, .value.width * .value.height]) | .key) as $rate
        | ($m | max_by([.value.width * .value.height, .value.refresh]) | .key) as $res
        | (if $out.current == $rate then [$res, "1.5"] else [$rate, "1"] end) as [$i, $scale]
        | $out.modes[$i]
        | "\(.width)x\(.height)@\(.refresh) \($scale)"')

      wm set-mode "$output" "''${target% *}"
      wm set-scale "$output" "''${target#* }"
    '';
  };

  powerMenu = mkMenu {
    name = "power";
    menu = [
      # systemctl, not sudo: polkit allows the active local session, and
      # sudo has no tty to prompt on when spawned from a keybind
      {
        key = "q";
        desc = "SHUT DOWN";
        cmd = "systemctl poweroff";
      }
      {
        key = "r";
        desc = "REBOOT";
        cmd = "systemctl reboot";
      }
      {
        key = "l";
        desc = "LOG OUT";
        cmd = "${lib.getExe pkgs.wm} quit";
      }
    ]
    ++ lib.optional canSuspend {
      key = "s";
      desc = "SUSPEND";
      cmd = "systemctl suspend";
    }
    # nix-modules/idle-low-power.nix; otherwise only starts after a while without input
    ++ lib.optional idleMode.enable {
      key = "i";
      desc = "IDLE MODE ON/OFF";
      cmd = lib.getExe idleMode.toggle;
    };
  };

  audioMenu = mkMenu {
    name = "audio";
    menu = [
      {
        key = "p";
        desc = "PLAY/PAUSE";
        cmd = "playerctl play-pause";
      }
      {
        key = "l";
        desc = "NEXT";
        cmd = "playerctl next";
      }
      {
        key = "h";
        desc = "PREVIOUS";
        cmd = "playerctl previous";
      }
      {
        key = "k";
        desc = "VOL UP";
        cmd = "wpctl set-volume @DEFAULT_AUDIO_SINK@ 10%+";
      }
      {
        key = "j";
        desc = "VOL DOWN";
        cmd = "wpctl set-volume @DEFAULT_AUDIO_SINK@ 10%-";
      }
      {
        key = "m";
        desc = "MUTE/UNMUTE OUT";
        cmd = "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle";
      }
      {
        key = "i";
        desc = "MUTE/UNMUTE IN";
        cmd = "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle";
      }
      {
        key = "s";
        desc = "AUDIO SETTINGS";
        cmd = "easyeffects";
      }
    ]
    # nix-modules/airpods.nix; Blueman no longer auto-connects them
    ++ lib.optional (airpods.address != null) {
      key = "a";
      desc = "CONNECT AIRPODS";
      cmd = lib.getExe airpods.connect;
    };
  };

  displayMenu = mkMenu {
    name = "display";
    menu = [
      {
        key = "k";
        desc = "BRIGHTNESS UP";
        cmd = "brightnessctl set +10%";
      }
      {
        key = "j";
        desc = "BRIGHTNESS DOWN";
        cmd = "brightnessctl set 10%-";
      }
      {
        key = "m";
        desc = "HDMI MAX RES / MAX REFRESH";
        cmd = lib.getExe hdmiModeToggle;
      }
    ];
  };

  runMenu = mkMenu {
    name = "run";
    menu = [
      {
        key = "t";
        desc = "TERMINAL";
        cmd = launch terminal;
      }
      {
        key = "m";
        desc = "MUSIC";
        cmd = launch music;
      }
      {
        key = "e";
        desc = "MAIL";
        cmd = launch mail;
      }
      {
        key = "d";
        desc = "DISCORD";
        cmd = launch "vesktop";
      }
      {
        key = "s";
        desc = "M0XYY";
        cmd = launch "${terminal} 'streamlink twitch.tv/m0xyy 720p60 --player mpv --twitch-low-latency & TERM=xterm-kitty twt'";
      }
      {
        key = "y";
        desc = "YOUTUBE";
        cmd = launch "${terminal} pipe-viewer";
      }
    ];
  };

  browserMenu = mkMenu {
    name = "browser";
    menu = [
      {
        key = "b";
        desc = "DEFAULT";
        cmd = launch browser;
      }
      {
        key = "f";
        desc = "FIREFOX";
        cmd = launch "firefox-beta";
      }
      {
        key = "z";
        desc = "ZEN BROWSER";
        cmd = launch "zen-beta";
      }
      {
        key = "e";
        desc = "EDGE";
        cmd = launch "microsoft-edge";
      }
    ];
  };

  directoriesMenu = mkMenu {
    name = "directories";
    menu = [
      {
        key = "t";
        desc = "TEMP";
        cmd = launch "${fileManager} ~/Documents/temp";
      }
      {
        key = "d";
        desc = "DOWNLOADS";
        cmd = launch "${fileManager} ~/Downloads";
      }
    ];
  };

  queryMenu = mkMenu {
    name = "query";
    menu = [
      {
        key = "a";
        desc = "APPS";
        cmd = "${appQuery}";
      }
      {
        key = "h";
        desc = "HOME MANAGER OPTIONS";
        cmd = "xdg-open 'https://${homeManagerQuery}'";
      }
      {
        key = "c";
        desc = "CLIPBOARD";
        cmd = "${clipboardHistoryQuery}";
      }
    ];
  };

  utilityMenu = mkMenu {
    name = "utility";
    menu = [
      {
        key = "p";
        desc = "PRINT-SCREEN";
        cmd = "grim -g \"$(slurp)\" - | swappy -f - | wl-copy";
      }
      {
        key = "c";
        desc = "COLOR PICKER";
        cmd = "hyprpicker -a";
      }
      {
        key = "r";
        desc = "SPEED READER";
        cmd = launch "${terminal} speed-read";
      }
      {
        key = "e";
        desc = "EMOJI PICKER";
        cmd = characterPicker [];
      }
      {
        key = "k";
        desc = "KAOMOJI PICKER";
        cmd = characterPicker ["--prompt" "(^o^) " "--files" "kaomoji"];
      }
      {
        key = "y";
        desc = "AI YAP SESH";
        cmd = "ags request toggleHAL";
      }
    ];
  };

  systemMenu = mkMenu {
    name = "system";
    menu = [
      {
        key = "r";
        desc = "RELOAD DESKTOP";
        # Detached: restarting waits on the circadian lookup (up to 20 s offline)
        cmd = "setsid -f ${lib.getExe reloadDesktop}";
      }
      {
        key = "z";
        desc = "TOGGLE ZEN MODE";
        cmd = "ags request zenable";
      }

      {
        key = "p";
        desc = "POWER MENU...";
        cmd = "${lib.getExe powerMenu}";
      }
      {
        key = "a";
        desc = "AUDIO MENU...";
        cmd = "${lib.getExe audioMenu}";
      }
      {
        key = "d";
        desc = "DISPLAY MENU...";
        cmd = "${lib.getExe displayMenu}";
      }
    ];
  };
in {
  home.packages = [
    runMenu
    browserMenu
    directoriesMenu
    queryMenu
    utilityMenu
    systemMenu
    powerMenu
    audioMenu
    displayMenu
  ];
}
