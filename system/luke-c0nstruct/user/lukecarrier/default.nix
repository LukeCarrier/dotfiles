{
  config,
  lib,
  pkgs,
  inputs,
  permittedInsecurePackages,
  ...
}:
let
  inherit (lib) getExe;
in
{
  imports = [
    inputs.niri.homeModules.niri
    inputs.nirivana.homeManagerModules.default
    inputs.vicinae.homeManagerModules.default
    inputs.hex.homeManagerModules.default
    inputs.nix-flatpak.homeManagerModules.nix-flatpak
    inputs.sops-nix.homeManagerModules.sops
    ../../../../component/nix/home.nix
    ../../../../employer/throwparty/throwparty.nix
    ../../../../component/docker/docker.nix
    ../../../../component/shell-essential/shell-essential.nix
    ../../../../component/fonts/fonts.nix
    ../../../../component/readline/readline.nix
    ../../../../component/kanshi/kanshi.nix
    ../../../../component/gnome-headless/gnome-headless.nix
    ../../../../component/vicinae/vicinae.nix
    ../../../../component/noctalia/noctalia.nix
    ../../../../component/niri/niri.nix
    ../../../../component/bash/bash.nix
    ../../../../component/fish/fish.nix
    ../../../../component/fish/default.nix
    ../../../../component/zsh/zsh.nix
    ../../../../component/direnv/direnv.nix
    ../../../../component/firefox/firefox.nix
    ../../../../component/bitwarden/bitwarden.nix
    ../../../../component/handy/nixos-home.nix
    ../../../../component/hex/hex.nix
    ../../../../component/goose/goose.nix
    ../../../../component/opencode/opencode.nix
    ../../../../component/claude-code/claude-code.nix
    ../../../../component/codex/codex.nix
    ../../../../component/openssh/openssh.nix
    ../../../../component/atuin/atuin.nix
    ../../../../component/starship/starship.nix
    ../../../../component/tmux/tmux.nix
    ../../../../component/helix/helix.nix
    ../../../../component/vim/vim.nix
    ../../../../component/vscode/vscode.nix
    ../../../../component/zed/zed.nix
    ../../../../component/gnupg/gnupg.nix
    ../../../../component/git/git.nix
    ../../../../component/jj/jj.nix
    ../../../../component/zoxide/zoxide.nix
    ../../../../component/ghostty/ghostty.nix
    ../../../../component/ghostty/default.nix
    ../../../../component/rust/cargo.nix
    ../../../../component/aws/aws.nix
    ../../../../component/helm/helm.nix
    ../../../../component/kubernetes-client/kubernetes-client.nix
  ];

  home = {
    stateVersion = "26.05";

    username = "lukecarrier";
    homeDirectory = "/home/lukecarrier";

    packages = with pkgs; [
      asciinema
      crane
      lumen
      skopeo
      hibiki
      obsbot-camera-control-cli
      obsbot-camera-control-gui
      nautilus
      tardy
    ];
  };

  sops.defaultSopsFile = ../../../../secrets/employer-throwparty.yaml;

  nixpkgs.config = {
    allowUnfreePredicate =
      let
        names = [
          "claude-code"
          "obsbot-sdk"
          "terraform"
          "vscode-extension-github-copilot"
          "vscode-extension-github-copilot-chat"
          "vscode-extension-ms-vscode-remote-remote-containers"
          "vscode-extension-ms-vsliveshare-vsliveshare"
        ];
      in
      pkg: builtins.elem (lib.getName pkg) names;

    inherit permittedInsecurePackages;
  };

  sops.age.keyFile = lib.mkForce "${config.home.homeDirectory}/.config/sops/age/keys.txt";

  programs.mcp.servers.excalidraw = {
    command = getExe pkgs.excalidraw-mcp-app ;
    args = [ "--stdio" ];
  };

  sops.secrets.home-assistant-token = {
    sopsFile = ../../../../secrets/personal.yaml;
    format = "yaml";
    key = "mcp/home-assistant";
  };

  programs.mcp.servers.homeassistant = {
    command = lib.getExe (pkgs.writeShellApplication {
      name = "mcp-homeassistant";
      runtimeInputs = [ pkgs.mcp-remote ];
      text = ''
        exec mcp-remote https://homeassistant.peacehaven.carrier.family/api/mcp \
          --header "Authorization: Bearer $(cat ${lib.escapeShellArg config.sops.secrets.home-assistant-token.path})"
      '';
    });
    enabled = false;
  };

  services.nirivana = {
    enable = true;

    applications = {
      # Flatpak apps record their sandbox executable, which does not exist on
      # the host, so they need an explicit command.
      bitwarden = {
        command = [
          "flatpak"
          "run"
          "com.bitwarden.desktop"
        ];
        policy = "per-window";
      };
      "org.mozilla.thunderbird" = {
        command = [
          "flatpak"
          "run"
          "org.mozilla.thunderbird"
        ];
        policy = "per-window";
      };

      # These apps open a new window per invocation, so one launch per recorded
      # window restores their window count and workspaces.
      firefox.policy = "per-window";
      "com.mitchellh.ghostty".policy = "per-window";
      "dev.zed.Zed".policy = "per-window";
      "ai.opencode.desktop".policy = "per-window";
    };

    presets.project = {
      workspace = "{repo}";

      windows = [
        # jjui in the repo. Disable ghostty's single-instance handoff so each
        # launch owns the window it opens.
        {
          command = [
            "ghostty"
            "--gtk-single-instance=false"
            "--working-directory=${config.home.homeDirectory}/Code/{repo}"
            "-e"
            "jjui"
          ];
          app_id = "com.mitchellh.ghostty";
          cwd = "${config.home.homeDirectory}/Code/{repo}";
        }
        # Zed in the repo.
        {
          command = [
            "zeditor"
            "${config.home.homeDirectory}/Code/{repo}"
          ];
          app_id = "dev.zed.Zed";
          cwd = "${config.home.homeDirectory}/Code/{repo}";
        }
        # Second project shell.
        {
          command = [
            "ghostty"
            "--gtk-single-instance=false"
            "--working-directory=${config.home.homeDirectory}/Code/{repo}"
          ];
          app_id = "com.mitchellh.ghostty";
          cwd = "${config.home.homeDirectory}/Code/{repo}";
        }
      ];
    };
  };

  programs.home-manager.enable = true;

  dconf.settings = {
    "org/gnome/desktop/interface".color-scheme = "prefer-dark";
  };

  fonts.fontconfig.hinting = lib.mkForce "slight";

  xdg.configFile."fontconfig/conf.d/10-subpixel.conf".text = ''
    <?xml version="1.0"?>
    <!DOCTYPE fontconfig SYSTEM "fonts.dtd">
    <fontconfig>
      <match target="font">
        <edit name="rgba" mode="assign"><const>rgb</const></edit>
        <edit name="lcdfilter" mode="assign"><const>lcddefault</const></edit>
        <edit name="hintstyle" mode="assign"><const>hintslight</const></edit>
        <edit name="antialias" mode="assign"><bool>true</bool></edit>
      </match>
    </fontconfig>
  '';
}
