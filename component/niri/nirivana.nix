{
  config,
  lib,
  pkgs,
  ...
}:
{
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
      "com.slack.Slack".command = [
        "flatpak"
        "run"
        "com.slack.Slack"
      ];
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
      "ai.opencode.desktop" = {
        # The recorded executable is Electron itself, not the app.
        command = [ (lib.getExe pkgs.opencode-desktop) ];
        policy = "per-window";
      };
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
}
