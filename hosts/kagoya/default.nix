{ ... }:

{
  imports = [
    ./disk-config.nix
    ./hardware-configuration.nix
  ];

  virtualisation.docker.enable = true;

  # Bootloader: Legacy BIOS + GRUB
  boot.loader.grub = {
    enable = true;
  };

  # Hostname
  networking.hostName = "kagoya";

  # Network: systemd-networkd
  networking.useDHCP = false;
  networking.nameservers = [
    "210.134.55.219"
    "210.134.48.31"
  ];

  systemd.network.enable = true;

  systemd.network.networks."10-ens3" = {
    matchConfig.Name = "ens3";

    address = [
      "220.145.130.162/23"
    ];

    routes = [
      { Gateway = "220.145.130.1"; }
    ];

    networkConfig.IPv6AcceptRA = true;

    linkConfig.RequiredForOnline = "routable";
  };

  # Locale
  time.timeZone = "Asia/Tokyo";
  i18n.defaultLocale = "en_US.UTF-8";

  # User
  users.users.ardotsis = {
    isNormalUser = true;
    description = "ar.sis";
    extraGroups = [
      "wheel" 
      "docker" 
    ];

    hashedPasswordFile = "/etc/secrets/ardotsis-password";

    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEw+6vzm3sc0bo3otIC/soWB4mfjncY6xNEkj+G5wN4B ardotsis@windows"
    ];
  };

  security.sudo.wheelNeedsPassword = false;

  # SSH
  services.openssh = {
    enable = true;
    openFirewall = true;

    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
    };
  };

  # Editor
  programs.neovim = {
    enable = true;
    defaultEditor = true;
    viAlias = true;
    vimAlias = true;
  };

  system.stateVersion = "26.11";
}
