{ pkgs, ... }:

{
  imports = [
    ./disk-config.nix
  ];

  # VMware guest support
  virtualisation.vmware.guest.enable = true;

  # Bootloader: UEFI
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  # Network
  networking.hostName = "nixos";
  networking.networkmanager.enable = true;

  # Locale
  time.timeZone = "Asia/Tokyo";
  i18n.defaultLocale = "en_US.UTF-8";

  # KDE Plasma 6
  services.xserver.enable = true;
  services.displayManager.sddm.enable = true;
  services.desktopManager.plasma6.enable = true;

  # Audio
  services.pulseaudio.enable = false;
  security.rtkit.enable = true;

  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
  };

  # User
  users.users.kana = {
    isNormalUser = true;
    description = "kana";
    extraGroups = [ "wheel" "networkmanager" ];

    # Password hash supplied during installation.
    hashedPasswordFile = "/etc/secrets/kana-password";

    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIImcb1QzMP4076OAQ3bowstV9ueSKHXxmlshqtQaiLSz nixos-vmware"
    ];
  };

  # SSH
  services.openssh.enable = true;

  # Applications
  programs.neovim = {
    enable = true;
    defaultEditor = true;
    viAlias = true;
    vimAlias = true;
  };

  programs.firefox.enable = true;

  users.users.kana.packages = with pkgs; [
    kdePackages.kate
  ];

  system.stateVersion = "26.11";
}
