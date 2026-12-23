# Dad's laptop: the old Lenovo Legion with KDE Plasma, for someone used to Windows.
# Install: `nixos-install --flake <repo>/main#dad`, then set both passwords:
#   nixos-enter --root /mnt -c 'passwd dad'
#   nixos-enter --root /mnt -c 'passwd hedonicadapter'
{
  inputs,
  pkgs,
  ...
}: {
  imports = [./hardware-configuration.nix ../laptop/gpu.nix];

  networking.hostName = "dad";
  networking.networkmanager.enable = true;

  boot.loader = {
    efi.canTouchEfiVariables = true;
    systemd-boot = {
      enable = true;
      editor = false;
      configurationLimit = 10; # previous versions stay in the boot menu
    };
  };

  # Desktop
  services.desktopManager.plasma6.enable = true;
  services.displayManager = {
    sddm.enable = true;
    sddm.wayland.enable = true;
    hiddenUsers = ["hedonicadapter"]; # only Dad on the login screen
  };
  services.power-profiles-daemon.enable = true; # Plasma's battery menu

  time.timeZone = "Europe/Stockholm";
  i18n.defaultLocale = "sv_SE.UTF-8";
  services.xserver.xkb.layout = "se";
  console.keyMap = "sv-latin1";

  # Apps
  nixpkgs.config.allowUnfree = true;
  programs.firefox = {
    enable = true;
    languagePacks = ["sv-SE"];
    policies.ExtensionSettings."uBlock0@raymondhill.net" = {
      installation_mode = "normal_installed";
      install_url = "https://addons.mozilla.org/firefox/downloads/latest/ublock-origin/latest.xpi";
    };
  };
  environment.systemPackages = with pkgs; [
    onlyoffice-desktopeditors # looks like Microsoft Office, opens its files
    vlc
    kdePackages.skanpage # scanning
    hunspellDicts.sv_SE
  ];
  fonts.packages = with pkgs; [
    corefonts # Arial, Times New Roman, ...
    noto-fonts
    noto-fonts-color-emoji
  ];

  # Plasma's app store (Discover) installs from Flathub
  services.flatpak.enable = true;
  systemd.services.flathub = {
    description = "Add the Flathub app store";
    wantedBy = ["multi-user.target"];
    wants = ["network-online.target"];
    after = ["network-online.target"];
    path = [pkgs.flatpak];
    script = "flatpak remote-add --system --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo";
    serviceConfig = {
      Type = "oneshot";
      Restart = "on-failure"; # no Wi-Fi yet
      RestartSec = 60;
    };
  };
  # Let Dad install and update apps without the admin password
  security.polkit.extraConfig = ''
    polkit.addRule(function(action, subject) {
      if (subject.user == "dad" && subject.local && subject.active && [
        "org.freedesktop.Flatpak.app-install",
        "org.freedesktop.Flatpak.runtime-install",
        "org.freedesktop.Flatpak.app-uninstall",
        "org.freedesktop.Flatpak.runtime-uninstall",
        "org.freedesktop.Flatpak.app-update",
        "org.freedesktop.Flatpak.runtime-update",
        "org.freedesktop.Flatpak.metadata-update",
        "org.freedesktop.Flatpak.appstream-update"
      ].indexOf(action.id) >= 0) {
        return polkit.Result.YES;
      }
    });
  '';

  # Sound, Bluetooth, network printers and scanners
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    pulse.enable = true;
  };
  hardware.bluetooth.enable = true;
  services.printing.enable = true;
  services.avahi = {
    enable = true;
    nssmdns4 = true;
    openFirewall = true;
  };
  hardware.sane = {
    enable = true;
    extraBackends = [pkgs.sane-airscan];
  };

  # Dad has no sudo; hedonicadapter is the admin account
  users.users = {
    dad = {
      isNormalUser = true;
      description = "Dad";
      extraGroups = ["networkmanager" "scanner" "lp"];
    };
    hedonicadapter = {
      isNormalUser = true;
      openssh.authorizedKeys.keys = ["ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJ3K6FA+Gy2wNolnPVeM7sNoy/Q9wj4mn3STOsF4ySOT sam.herman@xenit.se"];
      extraGroups = ["networkmanager" "wheel"];
    };
  };

  # Remote help: SSH over Tailscale only, key only. Run `sudo tailscale up` once.
  services.tailscale.enable = true;
  services.openssh = {
    enable = true;
    openFirewall = false;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
    };
  };
  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [22];

  # Security updates install in the background and apply at the next restart.
  # Config changes from this repo still need a manual `nixos-rebuild`.
  system.autoUpgrade = {
    enable = true;
    operation = "boot";
    dates = "19:00";
    flake = "${inputs.self.outPath}#dad";
    flags = ["--override-input" "nixpkgs-dad" "github:nixos/nixpkgs/nixos-26.11"];
  };
  nix = {
    settings.experimental-features = ["nix-command" "flakes"];
    gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 30d";
    };
    optimise.automatic = true;
  };

  system.stateVersion = "26.11";
}
