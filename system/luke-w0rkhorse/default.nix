{
  config,
  lib,
  inputs,
  modulesPath,
  ...
}:
{
  imports = [
    ./disk-config.nix
    ./disk-config-test.nix
    (modulesPath + "/installer/scan/not-detected.nix")
    inputs.disko.nixosModules.disko
    inputs.emed-nix.nixosModules.aws-cvpn
    inputs.emed-nix.nixosModules.emed-security-baseline
    inputs.lanzaboote.nixosModules.lanzaboote
    inputs.nix-flatpak.nixosModules.nix-flatpak
    inputs.sops-nix.nixosModules.sops
    inputs.vicinae.nixosModules.default
    ../../hw/thinkpad-l14.nix
    ../../platform/nixos/common.nix
    ../../platform/nixos/accounts.nix
    ../../platform/nixos/home-manager-first-login.nix
    ../../platform/nixos/region/en-gb.nix
    ../../platform/nixos/secure-boot.nix
    ../../platform/nixos/graphical.nix
    ../../platform/nixos/greeter/noctalia.nix
    ../../platform/nixos/containers.nix
    ../../platform/nixos/virt.nix
    ../../component/bootvine/nixos.nix
    ../../component/gnome-headless/nixos.nix
    ../../employer/emed/nixos.nix
    ../../component/niri/nixos.nix
    ../../component/airpods/nixos.nix
    ../../component/1password/nixos.nix
    ../../component/gnome-network-displays/gnome-network-displays.nix
  ];

  system.stateVersion = "26.05";

  hardware.facter.reportPath = ./facter.json;

  boot.binfmt = {
    emulatedSystems = [ "aarch64-linux" ];
    preferStaticEmulators = true;
  };

  sops.defaultSopsFile = ../../secrets/employer-emed.yaml;

  boot.lanzaboote.pkiBundle = lib.mkForce "/var/lib/sbctl";

  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };

  programs.gamescope.enable = true;

  networking = {
    hostName = "luke-w0rkhorse";
    domain = "peacehaven.carrier.family";
    hostId = "facd967a";
    firewall.extraInputRules = ''
      iifname "wlp0s20f3" ip saddr 192.168.9.77 ip daddr 192.168.9.18 tcp dport 24800 accept comment "Deskflow Wi-Fi client"
    '';
  };

  boot.zfs = {
    forceImportRoot = false;
    unsafeAllowHibernation = true;
  };

  dotfiles.graphical.responsiveness.zfsArcMax = 8 * 1024 * 1024 * 1024;

  # Resume must inspect the LUKS-backed swap LV before ZFS changes disk state.
  boot.initrd.systemd.services.zfs-import-w0rkhorse = {
    after = [ "systemd-hibernate-resume.service" ];
    script = lib.mkAfter ''
      ${config.boot.zfs.package}/sbin/zfs rollback -r w0rkhorse/root@blank
    '';
  };

  dotfiles.persistence = {
    enable = true;
    root = "/persist";
  };

  services = {
    upower = {
      criticalPowerAction = "PowerOff";
      percentageAction = 5;
    };
    zfs.autoScrub = {
      enable = true;
      pools = [ "w0rkhorse" ];
    };
  };

  boot.loader = {
    systemd-boot = {
      enable = true;
      configurationLimit = 3;
    };
    efi.canTouchEfiVariables = true;
  };

  nix.settings = {
    substituters = [
      "https://nix-community.cachix.org"
      "https://vicinae.cachix.org"
    ];
    trusted-substituters = [
      "https://nix-community.cachix.org"
      "https://vicinae.cachix.org"
    ];
    trusted-public-keys = [
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "vicinae.cachix.org-1:1kDrfienkGHPYbkpNj1mWTr7Fm1+zcenzgTizIcI3oc="
    ];
  };

  dotfiles.accounts.users.lukecarrier = {
    uid = 1000;
    initialPassword = "nixos";
    description = "Luke Carrier";
    extraGroups = [
      "input"
      "networkmanager"
      "wheel"
    ];
    authorizedKeys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJdSgkw5KbsBb2bE658DYljtOSYXd5PWYShAqvQfVupW luke+id_ed25519_2025@carrier.family"
    ];
  };

  services.openssh.settings = {
    KbdInteractiveAuthentication = false;
    PasswordAuthentication = false;
  };

  programs._1password-gui.polkitPolicyOwners = [ "lukecarrier" ];
}
