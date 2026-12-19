{
  description = "Luke Carrier's dotfiles";

  inputs = {
    agentkit = {
      url = "github:throwparty/agentkit?dir=nix";
      inputs = {
        flake-utils.follows = "flake-utils";
        nixpkgs.follows = "nixpkgs-unstable";
        rust-overlay.follows = "rust-overlay";
      };
    };
    asciinema = {
      url = "github:asciinema/asciinema";
      inputs = {
        flake-utils.follows = "flake-utils";
        nixpkgs.follows = "nixpkgs-unstable";
        rust-overlay.follows = "rust-overlay";
      };
    };
    ashell = {
      url = "github:MalpenZibo/ashell/main";
      inputs = {
        nixpkgs.follows = "nixpkgs-unstable";
        rust-overlay.follows = "rust-overlay-shim";
      };
    };
    claude-code = {
      url = "github:sadjow/claude-code-nix";
      inputs = {
        nixpkgs.follows = "nixpkgs-unstable";
      };
    };
    code-insiders = {
      url = "github:iosmanthus/code-insiders-flake";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    compass = {
      url = "github:throwparty/compass?dir=nix";
      inputs = {
        flake-utils.follows = "flake-utils";
        nixpkgs.follows = "nixpkgs-unstable";
        rust-overlay.follows = "rust-overlay";
      };
    };
    darwin = {
      url = "github:lnl7/nix-darwin";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    dagger = {
      url = "github:dagger/nix";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    emed-nix = {
      url = "git+ssh://git@github.com/emed-labs/nix";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    flake-utils = {
      url = "github:numtide/flake-utils";
      inputs.systems.follows = "systems";
    };
    handoff = {
      url = "github:xatuke/handoff";
      inputs.flake-utils.follows = "flake-utils";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    handy = {
      url = "github:cjpais/handy";
      inputs = {
        nixpkgs.follows = "nixpkgs-unstable";
        bun2nix.inputs.systems.follows = "systems";
      };
    };
    hex = {
      url = "github:anomalyco/hex";
      inputs = {
        home-manager.follows = "home-manager";
        nixpkgs.follows = "nixpkgs-unstable";
      };
    };
    home-manager = {
      url = "github:nix-community/home-manager/master";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    impermanence = {
      url = "github:nix-community/impermanence";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    lanzaboote = {
      url = "github:nix-community/lanzaboote/master";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
      inputs.rust-overlay.follows = "rust-overlay";
    };
    mitos = {
      url = "github:mitos-editor/mitos";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    niri = {
      url = "github:epireyn/niri-flake";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    nirivana = {
      url = "git+ssh://git@github.com/throwparty/nirivana?dir=nix";
      inputs = {
        flake-utils.follows = "flake-utils";
        home-manager.follows = "home-manager";
        nixpkgs.follows = "nixpkgs-unstable";
        rust-overlay.follows = "rust-overlay-shim";
      };
    };
    niri-float-sticky = {
      url = "github:probeldev/niri-float-sticky";
      inputs = {
        flake-utils.follows = "flake-utils";
        nixpkgs.follows = "nixpkgs-unstable";
      };
    };
    nix-on-droid = {
      url = "github:nix-community/nix-on-droid/release-24.05";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    nixos-images = {
      url = "github:nix-community/nixos-images/079349fa2e5bbb103eb0226cb27915cf1c0d6f05";
      inputs.nixos-stable.follows = "nixpkgs-unstable";
      inputs.nixos-unstable.follows = "nixpkgs-unstable";
    };
    nixpkgs-kexec.url = "github:NixOS/nixpkgs/62a6469796b0f4dbeb575f2dd056197c92b7a12f";
    nixos-hardware = {
      url = "github:NixOS/nixos-hardware";
    };
    nix-flatpak.url = "github:gmodena/nix-flatpak/main";
    nix-rosetta-builder = {
      url = "github:cpick/nix-rosetta-builder";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    nix-std.url = "github:chessai/nix-std";
    nix-vscode-extensions = {
      url = "github:nix-community/nix-vscode-extensions";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    nixpkgs-unstable.url = "github:NixOS/nixpkgs";
    nur = {
      url = "github:nix-community/NUR";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    rust-overlay-shim = {
      url = "path:./package/rust-overlay-shim";
    };
    shanocast = {
      url = "github:rgerganov/shanocast";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    systems = {
      url = "path:./flake.systems.nix";
      flake = false;
    };
    tardy = {
      url = "github:throwparty/tardy?dir=nix";
      inputs = {
        flake-utils.follows = "flake-utils";
        nixpkgs.follows = "nixpkgs-unstable";
        rust-overlay.follows = "rust-overlay-shim";
      };
    };
    throwparty = {
      url = "git+ssh://git@github.com/throwparty/nix";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    vicinae = {
      url = "github:vicinaehq/vicinae";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    wezterm = {
      url = "github:wez/wezterm/main?dir=nix";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    wpaperd = {
      url = "github:danyspin97/wpaperd";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
      inputs.rust-overlay.follows = "rust-overlay-shim";
    };
  };

  outputs =
    {
      agentkit,
      asciinema,
      ashell,
      claude-code,
      code-insiders,
      compass,
      dagger,
      darwin,
      disko,
      emed-nix,
      flake-utils,
      handoff,
      handy,
      hex,
      home-manager,
      impermanence,
      lanzaboote,
      mitos,
      niri,
      nirivana,
      niri-float-sticky,
      nixos-hardware,
      nix-flatpak,
      nix-on-droid,
      nix-rosetta-builder,
      nix-vscode-extensions,
      nixos-images,
      nixpkgs-kexec,
      nixpkgs-unstable,
      nur,
      rust-overlay,
      shanocast,
      sops-nix,
      wezterm,
      wpaperd,
      tardy,
      throwparty,
      vicinae,
      ...
    }:
    let
      desktopBackground = "~/Pictures/Wallpaper";
      permittedInsecurePackages = [ "electron-39.8.10" ];
      pkgsForSystem =
        {
          pkgs,
          system,
          config ? { },
        }:
        let
          flakeUnfree = [
            # Add only unfree packages provided by this flake here. All others
            # belong in individual system and home manager configurations.
            "obsbot-sdk"
          ];
          overlays = [
            # Mic92/sops-nix#983
            (final: prev: {
              buildGo125Module = prev.buildGoModule;
            })
            agentkit.overlays.default
            claude-code.overlays.default
            code-insiders.overlays.default
            compass.overlays.default
            dagger.overlays.default
            handoff.overlays.default
            (final: prev: {
              airpods-handoff = prev.airpods-handoff.overrideAttrs (old: {
                patches = (old.patches or [ ]) ++ [
                  ./package/airpods-handoff/pr-5.patch
                  ./package/airpods-handoff/refresh-audio-device.patch
                  ./package/airpods-handoff/connect-audio-profile.patch
                  ./package/airpods-handoff/airpods-playback-only.patch
                  ./package/airpods-handoff/reconnect-while-connected.patch
                  ./package/airpods-handoff/restore-after-drop.patch
                ];
              });
            })
            mitos.overlays.default
            niri.overlays.niri
            nix-vscode-extensions.overlays.default
            nur.overlays.default
            rust-overlay.overlays.default
            tardy.overlays.default
            wpaperd.overlays.default
            (final: prev: {
              wpaperd = prev.wpaperd.overrideAttrs (old: {
                cargoBuildFlags = (old.cargoBuildFlags or [ ]) ++ [
                  "--features"
                  "wpaperd/avif"
                ];
                nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ prev.rust-jemalloc-sys ];
                buildInputs = (old.buildInputs or [ ]) ++ [ prev.dav1d ];
              });
            })
            (final: prev: {
              # nix-direnv 3.2.0 refreshes gcroots by touching
              # `flake-profile-*`/`nix-profile-*`, which also matches the
              # regular `*.rc` cache files that use_flake/use_nix pass to
              # watch_file. Every shell load therefore invalidates every other
              # shell's watch and they all reload on every prompt in a loop.
              # Upstream deleted the function in 94e4fe0; keep the nh gcroot
              # refresh but only touch the gcroots (symlinks).
              nix-direnv = prev.nix-direnv.overrideAttrs (_: {
                src = prev.nix-direnv.unresholved.overrideAttrs (old: {
                  patches = (old.patches or [ ]) ++ [
                    ./package/nix-direnv/only-touch-symlinked-gcroots.patch
                  ];
                });
              });
            })
            (final: prev: {
              fwupd = prev.fwupd.overrideAttrs (old: {
                mesonFlags = (old.mesonFlags or []) ++ [ "-Defi_app_location=/run/fwupd-efi" ];
              });
            })
            (final: prev: {
              # accounts-servicedaemon.c:712 refuses to enumerate systemd-homed
              # users once /etc/shadow holds MAX_LOCAL_USERS (50) entries, which
              # this host exceeds via systemd-sysusers. Raise the cap so
              # ListCachedUsers includes homed users (e.g. lukecarrier) for the
              # greeter.
              accountsservice = prev.accountsservice.overrideAttrs (old: {
                env = (old.env or { }) // {
                  NIX_CFLAGS_COMPILE = toString [
                    (old.env.NIX_CFLAGS_COMPILE or "")
                    "-DMAX_LOCAL_USERS=4096"
                  ];
                };
              });
            })
            (final: prev: {
              # cargoUseSystemLibs (cargo-setup-hook.sh) exports
              # ZSTD_SYS_USE_PKG_CONFIG=1 and expects the matching system
              # library to be supplied.
              asciinema = asciinema.packages.${system}.default.overrideAttrs (old: {
                nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ prev.pkg-config ];
                buildInputs = (old.buildInputs or [ ]) ++ [ prev.zstd ];
              });
              ashell = ashell.packages.${system}.default;
              # NixOS/nixpkgs#535887
              cantarell-fonts = prev.cantarell-fonts.overrideAttrs (old: {
                nativeBuildInputs = map (
                  drv: if (drv.pname or null) == "afdko" then prev.python3.pkgs.afdko else drv
                ) old.nativeBuildInputs;
              });

              handy = handy.packages.${system}.handy.overrideAttrs (old: {
                # cargoUseSystemLibs (cargo-setup-hook.sh) exports
                # LIBSQLITE3_SYS_USE_PKG_CONFIG=1 and expects the matching
                # system library to be supplied.
                buildInputs = (old.buildInputs or [ ]) ++ [
                  prev.sqlite
                  prev.wtype
                ];
                patches = (old.patches or [ ]) ++ [ ./package/handy/pr-1337.patch ];
                # https://github.com/cjpais/Handy/issues/2166
                # Upstream sets this to 1; the WebKit UI renders incorrectly with
                # the dmabuf renderer disabled. Appended last so it wins over the
                # --set-default in the upstream preFixup.
                preFixup = (old.preFixup or "") + ''
                  gappsWrapperArgs+=(--set WEBKIT_DISABLE_DMABUF_RENDERER 0)
                '';
              });
              hex = hex.packages.${system}.hex.overrideAttrs (_: {
                # rune_ui's history tests call labs::apply, which writes the
                # process-global Labs gates. In parallel, another test can
                # turn Dictation stats off between the frame that opens the
                # dialog and the one that draws it, so the new stats dialog
                # tests fail at random. Run the suite one test at a time
                # until hex isolates those gates.
                dontUseCargoParallelTests = true;
              });
              niri = niri.packages.${system}.niri-unstable.overrideAttrs (old: {
                patches = (old.patches or [ ]) ++ [
                  # niri-wm/niri#4382: column navigation with trackpoint swipe gestures.
                  ./package/niri/focus-ring-shaders.patch
                  ./package/niri/pr-4382.patch
                  ./package/niri/minimize-windows.patch
                ];
              });
              vicinae = vicinae.packages.${system}.default.override {
                # Match Numen's compiler; GCC 15 cannot link its GCC 16 libstdc++ symbols.
                gcc15Stdenv = prev.stdenv;
              };
            })
            (
              final: prev:
              let
                callPackage' = prev.callPackage;
                aws-cli-tools = callPackage' ./package/aws-cli-tools { };
                bw-cli-tools = callPackage' ./package/bw-cli-tools { };
                docker-cli-tools = callPackage' ./package/docker-cli-tools { };
                github-cli-tools = callPackage' ./package/github-cli-tools { };
                deskflow = callPackage' ./package/deskflow { deskflow = prev.deskflow; };
                dotfiles-meta = callPackage' ./package/dotfiles-meta { };
                eis-bridge = callPackage' ./package/eis-bridge { };
                eww-niri-workspaces = callPackage' ./package/eww-niri-workspaces { };
                excalidraw-mcp-app = callPackage' ./package/excalidraw-mcp-app { };
                floww = callPackage' ./package/floww { };
                ghidra-mcp = callPackage' ./package/ghidra-mcp { };
                ghidra-mcp-plugin = (callPackage' ./package/ghidra-mcp { }).ghidraPlugin;
                goose-cli = callPackage' ./package/goose/goose.nix { };
                goose-desktop = callPackage' ./package/goose/desktop.nix { inherit goose-cli; };
                grafana-mcp = callPackage' ./package/grafana-mcp { };
                hibiki = callPackage' ./package/hibiki { };
                kubernetes-client-tools = callPackage' ./package/kubernetes-client-tools { };
                mcp-remote = callPackage' ./package/mcp-remote { };
                monaspace-fonts = callPackage' ./package/monaspace-fonts { };
                niri-input-portal = callPackage' ./package/niri-input-portal { };
                nx-tools = callPackage' ./package/nx-tools { };
                obsbot-camera-control = callPackage' ./package/obsbot-camera-control { };
                onepassword-tools = callPackage' ./package/onepassword-tools { };
                rift = callPackage' ./package/rift { };
                sheets-cli = callPackage' ./package/sheets-cli { };
                stklos = callPackage' ./package/stklos { };
                toon-cli = callPackage' ./package/toon-cli { };
                wireloom-cli = callPackage' ./package/wireloom-cli { };
              in
              {
                inherit
                  aws-cli-tools
                  bw-cli-tools
                  docker-cli-tools
                  github-cli-tools
                  dotfiles-meta
                  deskflow
                  eis-bridge
                  eww-niri-workspaces
                  excalidraw-mcp-app
                  floww
                  ghidra-mcp
                  ghidra-mcp-plugin
                  goose-cli
                  goose-desktop
                  grafana-mcp
                  hibiki
                  kubernetes-client-tools
                  mcp-remote
                  monaspace-fonts
                  niri-input-portal
                  nx-tools
                  onepassword-tools
                  rift
                  sheets-cli
                  stklos
                  toon-cli
                  wireloom-cli
                  ;

                obsbot-camera-control-obsbot-sdk = (obsbot-camera-control.override { }).obsbot-sdk;
                obsbot-camera-control-cli = (obsbot-camera-control.override { }).obsbot-camera-control-cli;
                obsbot-camera-control-gui = (obsbot-camera-control.override { }).obsbot-camera-control-gui;

                niri-float-sticky = niri-float-sticky.packages.${system}.niri-float-sticky;
                shanocast = shanocast.packages.${system}.default;
                wezterm = wezterm.packages.${system}.default;
              }
            )
            # eMed security agents (Cyberhaven, Falcon) overlays are applied by
            # emed-nix's nixosModules.emed-security-baseline, imported per-host
            # and enabled via employer/emed/nixos.nix.
          ];

          mergedConfig = config // {
            allowUnfreePredicate =
              pkg:
              builtins.elem (pkgs.lib.getName pkg) flakeUnfree || (config.allowUnfreePredicate or (_: false)) pkg;
            permittedInsecurePackages = permittedInsecurePackages ++ (config.permittedInsecurePackages or [ ]);
          };
        in
        import pkgs {
          config = mergedConfig;
          inherit system overlays;
        };
    in
    flake-utils.lib.eachDefaultSystem (
      system:
      let
        pkgs = pkgsForSystem {
          pkgs = nixpkgs-unstable;
          inherit system;
        };
        lib = import ./lib/node.nix {
          inherit pkgs;
          inherit (pkgs) stdenv;
        };
      in
      {
        devShells = import ./shell {
          lib = pkgs.lib // lib;
          inherit nixos-images nixpkgs-kexec pkgs;
        };

        packages = import ./package { inherit nixos-images nixpkgs-kexec pkgs; };
      }
    )
    // (import ./system {
      inherit
        darwin
        disko
        emed-nix
        hex
        home-manager
        impermanence
        lanzaboote
        niri
        nirivana
        nix-flatpak
        nix-on-droid
        nix-rosetta-builder
        nixos-hardware
        nixpkgs-unstable
        sops-nix
        throwparty
        vicinae
        pkgsForSystem
        desktopBackground
        permittedInsecurePackages
        ;
    });
}
