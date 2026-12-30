{ modulesPath, ... }:

{
  imports = [
    (modulesPath + "/installer/cd-dvd/installation-cd-minimal.nix")
  ];

  networking.hostName = "kagoya-installer";
  networking.useDHCP = false;

  services.cloud-init = {
    enable = true;
    network.enable = true;

    settings.datasource_list = [
      "ConfigDrive"
    ];
  };
}
