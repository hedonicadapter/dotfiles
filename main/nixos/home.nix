{
  inputs,
  outputs,
  pkgs,
  lib,
  config,
  osConfig,
  # Per-host outputs, from nixos/hosts/<host>/display.nix
  display,
  ...
}: let
  # Outputs, window rules and launcher binds shared by niri and Hyprland
  session = import ../home-manager-modules/compositor {inherit lib pkgs display;};
in {
  # You can import other home-manager modules here
  imports = with inputs; [
    ags.homeManagerModules.default
    # # ../cachix.nix
    # # matugen.nixosModules.default
    spicetify-nix.homeManagerModules.default
    nixcord.homeModules.nixcord
    neovim-flake.homeModules.default

    ../home-manager-modules/nvim.nix

    (import ../home-manager-modules/tmux.nix {inherit pkgs lib;})
    (import ../home-manager-modules/zsh.nix {inherit pkgs lib;})
    (import ../home-manager-modules/kitty.nix {inherit outputs pkgs lib config;})
    (import ../home-manager-modules/tofi.nix {inherit config lib outputs pkgs;})
    ../home-manager-modules/atuin.nix
    ../home-manager-modules/fzf.nix
    ../home-manager-modules/direnv.nix
    # ../home-manager-modules/ls-colors.nix
    # ../home-manager-modules/lsd.nix
    ../home-manager-modules/eza.nix
    # ../home-manager-modules/hints/hints.nix
    (import ../home-manager-modules/niri.nix {inherit outputs pkgs session;})
    (import ../home-manager-modules/bluetooth-sounds.nix {inherit pkgs session;})
    ../home-manager-modules/wlr-which-key/menus.nix

    (import ../home-manager-modules/nh.nix {flakeDir = "/etc/nixos/main";})
    (import ../home-manager-modules/git.nix {
      userName = "hedonicadapter";
      userEmail = "mailservice.samherman@gmail.com";
      inherit pkgs;
    })

    (import ../home-manager-modules/anti-sleep-neglector/service.nix {inherit outputs inputs config lib pkgs;})
    ../home-manager-modules/anti-food-neglector/service.nix
    (import ../home-manager-modules/fastfetch/default.nix {inherit outputs;})

    (import ../home-manager-modules/spicetify.nix {inherit inputs outputs pkgs;})
    # (import ../home-manager-modules/nixcord.nix {inherit outputs pkgs lib config;})
    ../home-manager-modules/firefox.nix
    ../home-manager-modules/zen-browser
    ../home-manager-modules/charybdis-flash.nix
    ../home-manager-modules/kdeconnect.nix
    ../home-manager-modules/stremio-service.nix
  ];

  home.username = "hedonicadapter";
  home.homeDirectory = "/home/hedonicadapter";

  services.anti-sleep-neglector = {
    enable = true;
  };
  services.anti-sleep-neglector-monitor = {
    enable = true;
  };
  services.anti-sleep-neglector-gamma = {
    enable = true;

    periods = {
      dawn = 4000.0;
      first_light = 4000.0;
      night = 3500.0;
      solar_noon = 7000.0;
      sunrise = 5500.0;
      sunset = 5000.0;
    };
    crt-effect = {
      enable = false;
      glowStrength = 0.52;
      glowRadius = 0.001;
      scanlineFrequency = 1500.0;
      scanlineIntensity = 0.03;
      curvatureStrength = 0.06;
      brightness = 0.0;
      contrast = 1.00;
    };
  };
  services.anti-sleep-neglector-wallpaper = {
    enable = true;
    wallpapersDir = "${config.home.homeDirectory}/Pictures/wallpapers";
  };
  services.anti-food-neglector.enable = true;

  # programs.matugen.enable = true;

  programs.ags = {
    enable = true;
    extraPackages = with inputs.ags.packages.${pkgs.system}; [
      io
      apps
      battery
      wireplumber
      bluetooth
      network
      notifd
      pkgs.libnotify
      tray
      mpris
      powerprofiles
      hyprland # compositor/hyprland.ts; unused under niri

      pkgs.gtksourceview
      pkgs.webkitgtk_4_1
      pkgs.accountsservice
    ];
    # configDir = ../home-manager-modules/ags;
    systemd.enable = true;
  };
  # Frozen main loop ignores SIGTERM; don't wait the default 90 s on restart
  systemd.user.services.ags.Service.TimeoutStopSec = 3;

  # Session daemons start with graphical-session.target, which niri and
  # Hyprland (hyprland-session.target) both reach
  services.wl-clip-persist = {
    enable = true;
    extraOptions = ["--all-mime-type-regex" "(?i)^(?!image/x-inkscape-svg).+"];
  };
  services.cliphist = {
    enable = true;
    allowImages = true;
    extraOptions = [];
  };

  home.packages = with pkgs;
    [
      inputs.zen-browser.packages."${system}".default
      google-chrome
      webcord
      neovide
      # transmission has been removed in favour of transmission_4
      # transmission
      hyprpicker
      (speed-read.override {xkbLayout = osConfig.services.xserver.xkb.layout;})
      lutris
      streamlink
      twitch-tui
      pipe-viewer # youtube cli
      yt-dlp # youtube to mp3
      resources
      # 26.05 lmstudio 0.4.15 fails: gm rejects bundled icon
      unstable.lmstudio # local LLM chat with built-in model downloader
      wm # output queries for scripts, niri or Hyprland

      ncdu
      alsa-utils
      grim
      slurp
      jq
      gh
      libGLU
      docker-compose
      lazydocker
      socat # for listening to unix socket events
      inputs.ags.packages.${pkgs.system}.io # expose ags cli
      rofimoji
      blender
      stremio-linux-shell
    ]
    # Languages
    ++ [
      go
      dart-sass
      sassc
      typescript
      bun
      cargo
      rustc
    ]
    # Language servers
    ++ [
      bash-language-server
      lua-language-server
      tailwindcss-language-server
      typescript-language-server
      # nodePackages."@astrojs/language-server"
      vscode-langservers-extracted
      yaml-language-server
      nil
      dockerfile-language-server-nodejs
      htmx-lsp
      sqls
      vim-language-server
    ]
    # Formatters & linters
    ++ [
      prettier
      prettierd
      alejandra
      stylua
      sqlfluff
    ]
    # Fonts
    ++ [
      nerd-fonts.symbols-only
      maple-mono.NF
      # cartograph-cf DMCA'd
      ultimate-oldschool-pc-font-pack
      glasstty-ttf
      material-symbols
    ]
    # AGS
    ++ [
      inputs.ags.packages.${pkgs.system}.notifd
      meson
      vala
      gdk-pixbuf
      json-glib
      gobject-introspection
    ];

  stylix.targets.hyprland.enable = lib.mkForce false; # INFO: stylix configures a deprecated shadow attribute
  wayland.windowManager.hyprland = {
    enable = true;
    package = pkgs.hyprland;
    systemd.enable = true;
    systemd.variables = ["--all"];
    configType = "lua";
    extraConfig = import ../home-manager-modules/hyprland/hyprland.lua.nix {
      inherit outputs lib inputs pkgs session;
      screenShader = config.services.anti-sleep-neglector-gamma.crt-effect.shader;
    };
    plugins = [
      #  TODO: marked broken
      # pkgs.hyprlandPlugins.hyprfocus
    ];
    xwayland.enable = true;
  };

  # TODO: null wallpaper workaround stylix #200
  services.hyprpaper.enable = lib.mkForce false;
  stylix.targets.hyprpaper.enable = lib.mkForce false;

  home.file = {
    ".config/ags" = {
      source = ../home-manager-modules/ags;
      recursive = true;
    };
    ".config/ags/style.scss".text = import ../home-manager-modules/ags/style.scss.nix {inherit outputs session;};
    ".config/ags/session.json".text = builtins.toJSON {
      inherit (session) animations screenGap windowGap;
      sounds = {inherit (session.sounds) keyboardModeOn keyboardModeOff;};
    };
    ".config/hypr" = {
      source = ../home-manager-modules/hyprland;
      recursive = true;
    };
    ".config/tofi/emoji-list.txt" = {
      source = ../home-manager-modules/emoji/list.txt;
    };
    "${config.home.homeDirectory}/Documents/notes/Braing/.obsidian/snippets/global.css".text = import ../home-manager-modules/obsidian/global.css.nix {inherit outputs;};
    ".oh-my-zsh/custom/themes" = {
      source = ../home-manager-modules/oh-my-zsh/themes;
      recursive = true;
    };
    ".config/fastfetch/logo.txt" = {
      source = ../home-manager-modules/fastfetch/logo.txt;
    };

    ".config/streamlink/config".source = ../home-manager-modules/streamlink/config;

  };

  programs.mpv = {
    enable = true;
    scripts = with pkgs.mpvScripts; [mpris autocrop];
    # Prefer English audio; falls back to default track
    config.alang = "en,eng,english";
  };

  programs.home-manager.enable = true;
  systemd.user.startServices = "sd-switch"; # Nicely reload system units when changing configs

  fonts.fontconfig.enable = true;

  gtk = {
    enable = true;
    # iconTheme.package = pkgs.fluent-icon-theme;
    # iconTheme.name = "Fluent";
    # cursorTheme.package = pkgs.callPackage ../home-manager-modules/oxygen-neon-cursors.nix {};
    # cursorTheme.name = "Oxygen-Neon";
  };

  xdg.mimeApps.defaultApplications = {
    "text/html" = "edge.desktop";
    "application/pdf" = "edge.desktop";
    "x-scheme-handler/http" = "edge.desktop";
    "x-scheme-handler/https" = "edge.desktop";
    "text/plain" = "neovide.desktop";
  };

  home.sessionVariables = {
    EDITOR = "neovide";
    NIXOS_OZONE_WL = "1";
    ZSH_CUSTOM = "${config.home.homeDirectory}/.oh-my-zsh/custom";
    XDG_CONFIG_HOME = "${config.home.homeDirectory}/.config";

    LD_LIBRARY_PATH = "${pkgs.stdenv.cc.cc.lib}/lib";
    XDG_RUNTIME_DIR = "/run/user/$UID";
    # WINIT_X11_SCALE_FACTOR = 0.75;

    # Fixes "Invalid Argument" errors when pushing high refresh rates
    AQ_NO_ATOMIC = "1";
    # Helps NVIDIA cards negotiate higher bandwidth on Wayland
    NVD_BACKEND = "direct";
  };

  # You should not change this value, even if you update Home Manager. If you do
  # want to update the value, then make sure to first check the Home Manager
  # release notes.
  home.stateVersion = "23.11";
}
