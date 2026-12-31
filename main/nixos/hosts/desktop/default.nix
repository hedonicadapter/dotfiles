# Desktop: Ryzen 7 9800X3D + RX 9060 XT (iGPU still present), Asus TUF B850I
{
  config,
  lib,
  pkgs,
  ...
}: {
  imports = [./hardware-configuration.nix];

  home-manager.extraSpecialArgs.display = import ./display.nix;

  networking.hostName = "desktop";

  # Motherboard sensors (NCT6799: fans, voltages)
  boot.kernelModules = ["nct6775"];

  # HDMI 2.1 FRL (>18 Gb/s, needed for 240 Hz): off by default until 7.4.
  # 0x400 = DC_FRL_MASK, 0x2 = upstream default (multi-mon mclk switch) kept.
  # Drop once kernel >= 7.4 enables FRL by default.
  boot.kernelParams = ["amdgpu.dcfeaturemask=0x402"];
  assertions = [
    {
      assertion = lib.versionAtLeast config.boot.kernelPackages.kernel.version "7.2";
      message = "amdgpu HDMI 2.1 FRL needs kernel >= 7.2; run `nix flake update nix-cachyos-kernel`.";
    }
  ];

  # GPU fan/power/clock control, works for iGPU and RX 9060 XT
  services.lact.enable = true;

  # ComfyUI (ROCm PyTorch) needs /dev/kfd and /dev/dri render nodes
  users.users.hedonicadapter.extraGroups = ["video" "render"];
  environment.systemPackages = [pkgs.comfyui];

  # Projector colour and dimming follow the LIFX "home" group (niri)
  home-manager.users.hedonicadapter.services.anti-sleep-neglector-lifx.enable = true;
  # Bulbs answer broadcasts from their own IP, which conntrack never matches
  networking.firewall.allowedUDPPorts = [
    config.home-manager.users.hedonicadapter.services.anti-sleep-neglector-lifx.port
  ];

  # AirPods: Blueman no longer auto-connects them (they took audio from the
  # phone); Super+S → A → A (audio menu) connects them
  services.airpods.address = "F8:CB:15:ED:A0:0C";

  services.home-assistant-docker.enable = true;
  # ZBT-2 stick, for the GRILLPLATS plugs
  services.thread-matter = {
    enable = true;
    backboneInterface = "wlp11s0";
  };

  # CPU in power saving and HDMI signal off after 30 min without input, but still
  # awake: Home Assistant runs here, and suspend would stop it
  services.idle-low-power = {
    enable = true;
    timeout = 30 * 60;
    # The projector is switched off by hand, but the GPU keeps sending it a picture:
    # 10 W with the signal, 5 W without. Set to false if it ever fails to come back
    screenOff = true;
  };

  # Suspend + Wake-on-LAN instead of running 24/7; shared config keeps sleep off for the laptop
  systemd.sleep.settings.Sleep.AllowSuspend = lib.mkForce "yes";
  # Magic-packet wake on every connection NetworkManager activates; flag values differ per type.
  # Also needs BIOS: APM Configuration → Power On By PCI-E enabled, ErP disabled.
  networking.networkmanager.connectionConfig = {
    "ethernet.wake-on-lan" = 64; # magic
    # MT7922 WoWLAN; only from suspend, and the router must keep the sleeping client associated
    "wifi.wake-on-wlan" = 8; # magic
  };
}
