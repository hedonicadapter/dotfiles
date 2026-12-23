# Lenovo Legion laptop: Intel CPU + Nvidia dGPU (PRIME offload)
{pkgs, ...}: {
  imports = [./hardware-configuration.nix ./gpu.nix];

  home-manager.extraSpecialArgs.display = import ./display.nix;

  networking.hostName = "nixos";

  environment.systemPackages = with pkgs; [
    gnumake # for lenovo-legion
    linuxHeaders # for lenovo-legion
    dmidecode # for lenovo-legion
    lenovo-legion
    acpi
    brightnessctl
  ];

  # Built-in keyboard only
  xremapCapsEsc.devices = ["AT Translated Set 2 keyboard" "ITE Tech. Inc. ITE Device(8910) Keyboard"];

  services.logind = {lidSwitch = "ignore";};

  services.thermald.enable = true;
  services.upower.enable = true; # battery

  services.tlp = {
    enable = true;
    settings = {
      START_CHARGE_THRESH_BAT0 = 40;
      STOP_CHARGE_THRESH_BAT0 = 80;

      # tlp diskid
      DISK_DEVICES = "nvme-CT1000P3SSD8_2321E6DAEA8C nvme-CT1000P3SSD8_2321E6DAEA8C_1 nvme-nvme.c0a9-323332314536444145413843-435431303030503353534438-00000001 ata-KINGSTON_SUV400S37240G_50026B776601F816";

      # tlp-stat -g
      INTEL_GPU_MIN_FREQ_ON_AC = 350000000;
      INTEL_GPU_MIN_FREQ_ON_BAT = 350000000;
      INTEL_GPU_MAX_FREQ_ON_AC = 900000000;
      INTEL_GPU_MAX_FREQ_ON_BAT = 800000000;
      INTEL_GPU_BOOST_FREQ_ON_AC = 1000000000;
      INTEL_GPU_BOOST_FREQ_ON_BAT = 900000000;

      # tlp-stat -p
      PLATFORM_PROFILE_ON_AC = "balanced";
      PLATFORM_PROFILE_ON_BAT = "low-power";

      # for intel-pstate
      CPU_MIN_PERF_ON_AC = 0;
      CPU_MAX_PERF_ON_AC = 85;
      CPU_MIN_PERF_ON_BAT = 0;
      CPU_MAX_PERF_ON_BAT = 70;

      CPU_BOOST_ON_AC = 1;
      NVIDIA_GPU_PERF_LEVEL_ON_AC = "high";

      RUNTIME_PM_ON_AC = "auto";
      RUNTIME_PM_ON_BAT = "auto";

      CPU_SCALING_GOVERNOR_ON_AC = "powersave";
      CPU_SCALING_GOVERNOR_ON_BAT = "powersave";

      USB_DENYLIST = "8087:0aaa";
      USB_EXCLUDE_BTUSB = 1;
      USB_AUTOSUSPEND = 0;
      RESTORE_DEVICE_STATE_ON_STARTUP = true;
    };
  };
}
