{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.dotfiles.graphical.responsiveness;
in
{
  options.dotfiles.graphical.responsiveness = {
    enable = lib.mkEnableOption "desktop responsiveness tuning under load" // {
      default = true;
    };

    zfsArcMax = lib.mkOption {
      type = lib.types.nullOr lib.types.ints.positive;
      default = null;
      example = 8 * 1024 * 1024 * 1024;
      description = "Upper bound on the ZFS ARC, in bytes. Left at the kernel default when null.";
    };

    zramMemoryPercent = lib.mkOption {
      type = lib.types.ints.between 1 100;
      default = 50;
      description = "Size of the zram swap device as a percentage of RAM.";
    };

    scheduler = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = "scx_bpfland";
      description = "sched_ext scheduler loaded by scx-loader. Disabled when null.";
    };

    backgroundSlice.memoryHigh = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = "16G";
      description = "MemoryHigh throttling threshold for the user background slice.";
    };
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      boot.kernelParams = lib.optional (
        cfg.zfsArcMax != null
      ) "zfs.zfs_arc_max=${toString cfg.zfsArcMax}";

      zramSwap = {
        enable = true;
        memoryPercent = cfg.zramMemoryPercent;
        algorithm = "zstd";
      };

      boot.kernel.sysctl = {
        "vm.swappiness" = lib.mkDefault 150;
        "vm.min_free_kbytes" = lib.mkDefault 262144;
      };

      services.scx-loader = lib.mkIf (cfg.scheduler != null) {
        enable = true;
        config.default_sched = cfg.scheduler;
      };

      systemd.oomd.enableUserSlices = true;

      systemd.user.slices."background".sliceConfig = {
        CPUWeight = 10;
        IOWeight = 30;
      }
      // lib.optionalAttrs (cfg.backgroundSlice.memoryHigh != null) {
        MemoryHigh = cfg.backgroundSlice.memoryHigh;
      };
    })
    {
      dotfiles.persistence.directories =
        lib.optionals config.networking.networkmanager.enable [
          "/etc/NetworkManager/system-connections"
          "/var/lib/NetworkManager"
        ]
        ++ lib.optional config.hardware.bluetooth.enable "/var/lib/bluetooth"
        ++ lib.optional config.services.colord.enable "/var/lib/colord"
        ++ lib.optional config.services.flatpak.enable "/var/lib/flatpak";

      environment.systemPackages = with pkgs; [
        # System management
        home-manager
        wirelesstools

        # Graphical sessions
        gnome-keyring
        gnome-software

        # Audio
        wiremix
      ];

      programs.vicinae.input-server.package = pkgs.vicinae;

      boot = {
        consoleLogLevel = lib.mkDefault 0;

        kernelModules = [
          # Dynamically loading this module means permissions don't get applied to
          # device nodes created when it's loaded, breaking some input methods.
          "uinput"
        ];

        kernelParams = [
          "quiet"
          "shell_on_fail"
          "loglevel=3"
          "rd.systemd.show_status=false"
          "rd.udev.log_level=3"
          "udev.log_priority=3"
        ];

        loader.timeout = 3;
      };

      systemd.sleep.settings.Sleep = {
        HibernateDelaySec = "30m";
        SuspendState = "mem";
      };

      services.udisks2.enable = true;

      services.udev.extraRules = ''
        SUBSYSTEM=="misc", KERNEL=="uinput", MODE="0660", GROUP="input"
      '';

      services.upower.enable = true;

      services.pulseaudio.enable = false;
      security.rtkit.enable = true;
      services.pipewire = {
        enable = true;
        alsa.enable = true;
        alsa.support32Bit = true;
        pulse.enable = true;

        raopOpenFirewall = true;

        extraConfig.pipewire = {
          "10-airplay" = {
            "context.modules" = [
              {
                name = "libpipewire-module-raop-discover";
              }
            ];
          };

          # The discovered AirPlay receiver advertises a session latency that is
          # not an integer multiple of its RTP packet time, and mod.raop-sink logs
          # ~33 warnings about it on every startup. Hold just that topic at error
          # level; the global level stays at the default so other warnings show.
          "99-raop-log" = {
            "context.properties"."log.level" = "mod.raop*:E";
          };
        };
      };

      powerManagement = {
        enable = true;
        cpuFreqGovernor = "ondemand";
      };

      hardware.bluetooth = {
        enable = true;
        powerOnBoot = true;
        input.General.UserspaceHID = true;
      };
      services.blueman.enable = true;

      networking.networkmanager.enable = true;

      # NetworkManager is the only DHCP client here. Otherwise the facter
      # networking module enables per-interface useDHCP and dhcpcd (which defaults
      # to on) manages every link, so both daemons lease the same interface: dhcpcd
      # flips the MAC back and forth, NM's supplicant interface asserts, and
      # dhcpcd segfaults in inet_getroutes() when the link is torn down during a
      # switch.
      hardware.facter.detected.dhcp.enable = lib.mkDefault false;
      networking.dhcpcd.enable = lib.mkDefault false;

      services.avahi = {
        enable = true;
        nssmdns4 = true;
        openFirewall = true;
        settings.publish = {
          "disable-publishing" = false;
          "disable-user-service-publishing" = false;
          "publish-addresses" = true;
        };
      };

      security.polkit.enable = true;

      services.xserver.enable = true;
      services.libinput.enable = true;

      # Won't have any effect on Niri, which we configure to use xwayland-satellite.
      programs.xwayland.enable = lib.mkForce true;
      security.pam.services.hyprlock = { };

      services.colord.enable = true;
      services.printing.enable = true;

      services.gvfs.enable = true;

      services.flatpak = {
        enable = true;
        package = pkgs.flatpak;
        overrides.global = {
          Context.filesystems = [ "/nix/store:ro" ];
          # NixOS's /etc/localtime resolves into /nix/store rather than the
          # /usr/share/zoneinfo layout flatpak expects, so the sandbox can't derive
          # the zone and apps (Slack, Chrome, ...) fall back to UTC. Inject TZ
          # directly so they never have to resolve the symlink.
          # See https://github.com/NixOS/nixpkgs/issues/238386
          Environment.TZ = config.time.timeZone;
        };
      };
    }
  ];
}
