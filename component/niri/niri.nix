{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) getExe getExe';
  kanshictl = getExe' pkgs.kanshi "kanshictl";
  niri = getExe' config.programs.niri.package "niri";
  niri-float-sticky = getExe pkgs.niri-float-sticky;
  systemctl = getExe' pkgs.systemd "systemctl";
  dbusUpdateActivationEnvironment = getExe' pkgs.dbus "dbus-update-activation-environment";
  xwaylandSatellite = getExe pkgs.xwayland-satellite;
  xwaylandSatelliteDisplay = ":1";
  workspaceRename = pkgs.writeShellScriptBin "niri-workspace-rename" ''
    niri="${niri}"
    jq="${getExe' pkgs.jq "jq"}"
    current="$("$niri" msg --json workspaces | "$jq" -r '.[] | select(.is_focused) | .name // ""')"
    name="$(${lib.concatStringsSep " " (map (entry: ''"${entry}"'') config.programs.niri.workspacePicker)} "$current" </dev/null)"
    if [[ "$name" == "" ]]; then
      "$niri" msg action unset-workspace-name
    else
      "$niri" msg action set-workspace-name "$name"
    fi
  '';
  zoomOverlayPositioner = pkgs.writeShellScriptBin "niri-zoom-overlay-positioner" ''
    set -o pipefail
    ${niri} msg --json event-stream | \
    while IFS= read -r event; do
      case "$event" in
        *Window*|*Workspace*) ;;
        *) continue ;;
      esac

      ${niri} msg --json windows | ${getExe' pkgs.jq "jq"} -r --argjson workspaces "$(${niri} msg --json workspaces)" '
        . as $windows
        | .[]
        | select((.app_id == "zoom" or .app_id == "us.zoom.Zoom") and (.title == "annotate_toolbar" or .title == "meeting topbar popup" or .title == "Meeting security" or .title == "Meeting info"))
        | . as $overlay
        | $windows[]
        | select(.app_id == $overlay.app_id and .title == "Meeting" and .pid == $overlay.pid)
        | . as $meeting
        | ($workspaces[] | select(.id == $meeting.workspace_id)) as $workspace
        | if $overlay.title == "annotate_toolbar" and ($overlay.layout.window_size[0] < 118 or $overlay.layout.window_size[0] > 122 or $overlay.layout.window_size[1] < 118 or $overlay.layout.window_size[1] > 122) then
            [$overlay.id, "120", "120", "resize"] | @tsv
          elif $overlay.workspace_id != $meeting.workspace_id then
            [$overlay.id, $workspace.output, ($workspace.name // ($workspace.idx | tostring)), "move"] | @tsv
          elif .layout.tile_pos_in_workspace_view == null or $overlay.layout.tile_pos_in_workspace_view == null then
            empty
          else
            (($meeting.layout.tile_pos_in_workspace_view[0] + ($meeting.layout.window_size[0] - $overlay.layout.window_size[0]) / 2 - $overlay.layout.tile_pos_in_workspace_view[0]) | round) as $dx
            | (($meeting.layout.tile_pos_in_workspace_view[1] + (if $overlay.title == "annotate_toolbar" then ($meeting.layout.window_size[1] - $overlay.layout.window_size[1]) / 2 else 100 end) - $overlay.layout.tile_pos_in_workspace_view[1]) | round) as $dy
            | select($dx != 0 or $dy != 0)
            | [$overlay.id, (if $dx >= 0 then "+" else "" end) + ($dx | tostring), (if $dy >= 0 then "+" else "" end) + ($dy | tostring), "position"]
            | @tsv
          end
      ' | while IFS=$'\t' read -r id x y action; do
        case "$action" in
          resize)
            ${niri} msg action set-window-width --id "$id" "$x"
            ${niri} msg action set-window-height --id "$id" "$y"
            ;;
          move)
            ${niri} msg action move-window-to-monitor --id "$id" "$x"
            ${niri} msg action move-window-to-workspace --window-id "$id" --focus false "$y"
            ;;
          position)
            ${niri} msg action move-floating-window --id "$id" --x="$x" --y="$y"
            ;;
        esac
      done
    done
  '';
  slackHuddleTiler = pkgs.writeShellScriptBin "niri-slack-huddle-tiler" ''
    set -o pipefail
    declare -A previews=()

    ${niri} msg --json event-stream | \
    ${getExe' pkgs.jq "jq"} --unbuffered -r '
      def slack_window:
        select(.app_id == "com.slack.Slack" and .title != null)
        | if .title == "Slack – Huddle preview" then
            [.id, "preview"]
          elif (.title | test("^.+ - .+ - Slack$")) then
            [.id, "joined"]
          else
            empty
          end
        | @tsv;

      if .WindowsChanged then
        .WindowsChanged.windows[] | slack_window
      elif .WindowOpenedOrChanged then
        .WindowOpenedOrChanged.window | slack_window
      elif .WindowClosed then
        [.WindowClosed.id, "closed"] | @tsv
      else
        empty
      end
    ' | while IFS=$'\t' read -r id event; do
      case "$event" in
        preview)
          previews["$id"]=1
          ;;
        joined)
          if [[ -v "previews[$id]" ]]; then
            unset 'previews[$id]'
            if ${niri} msg action move-window-to-tiling --id "$id"; then
              ${niri} msg action reset-window-height --id "$id"
            fi
          fi
          ;;
        closed)
          unset 'previews[$id]'
          ;;
      esac
    done
  '';
  urgent-color = "#ff0000";
  mainMod = "Super";
  moveMod = "Shift";
  spaceMod = "Alt";
in
{
  imports = [ ../xdg-desktop-portal-logind/xdg-desktop-portal-logind.nix ];

  options.programs.niri = {
    launcher = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [
        (getExe pkgs.wofi)
        "--allow-images"
        "--insensitive"
        "--show"
        "drun"
      ];
      description = "Command to spawn for the Super+Space application launcher. Set by the launcher component.";
    };
    workspacePicker = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Command to prompt for a workspace name (reads nothing from stdin). Receives the current workspace name, possibly empty, as its final argument. Set by the launcher component.";
    };
  };

  config = {
    home.packages = (
      with pkgs;
      [
        brightnessctl
        playerctl

        wl-clipboard
        wf-recorder
        crosspipe

        libnotify

        floww
      ]
    );

    xdg.portal = {
      enable = true;
      extraPortals = with pkgs; [
        niri-input-portal
        xdg-desktop-portal-gtk
        xdg-desktop-portal-gnome
      ];
      config.niri = {
        default = [
          "gtk"
          "gnome"
        ];
        "org.freedesktop.impl.portal.Access" = "gtk";
        "org.freedesktop.impl.portal.Clipboard" = "niri-input";
        "org.freedesktop.impl.portal.InputCapture" = "niri-input";
        "org.freedesktop.impl.portal.Notification" = "gtk";
        "org.freedesktop.impl.portal.ScreenCast" = "gnome";
        "org.freedesktop.impl.portal.Secret" = "gnome-keyring";
        "org.freedesktop.impl.portal.Settings" = "gtk";
      };
    };

    systemd.user.services = {
      # niri-flake polkit agent: keep it from starting before the graphical session
      niri-flake-polkit = {
        after = {
          "graphical-session.target" = true;
        };
      };

      niri-float-sticky = {
        Unit.Description = "Sticky floating windows for the Niri window manager";
        Install.WantedBy = [ "graphical-session.target" ];
        Service = {
          ExecStart = "${niri-float-sticky} -title '^Picture-in-Picture$' -title '^Meet – '";
          Restart = "on-failure";
          RestartSec = "2";
          # niri-float-sticky never calls sd_notify, so Type=notify leaves the
          # unit in "activating" until the 90s start timeout kills it. Type=exec
          # marks it started as soon as the binary has been exec'd.
          Type = "exec";
        };
      };

      niri-zoom-overlay-positioner = {
        Unit = {
          Description = "Position Zoom overlays over the meeting window";
          After = [ "niri.service" ];
        };
        Install.WantedBy = [ "graphical-session.target" ];
        Service = {
          ExecStart = "${getExe zoomOverlayPositioner}";
          Restart = "on-failure";
          RestartSec = "2";
          Type = "exec";
        };
      };

      niri-slack-huddle-tiler = {
        Unit = {
          Description = "Tile Slack huddles after the preview";
          After = [ "niri.service" ];
        };
        Install.WantedBy = [ "graphical-session.target" ];
        Service = {
          ExecStart = "${getExe slackHuddleTiler}";
          Restart = "on-failure";
          RestartSec = "2";
          Type = "exec";
        };
      };

      niri-xwayland-satellite = {
        Unit = {
          Description = "Xwayland Satellite";
          # Wait for niri's socket; avoids the NoCompositor crash that skips Post.
          After = [ "niri.service" ];
          # Finish (incl. Post) before the target consumers wait on.
          Before = [ "graphical-session.target" ];
        };
        Install.WantedBy = [ "graphical-session.target" ];
        Service = {
          Environment = "DISPLAY=${xwaylandSatelliteDisplay}";
          ExecStart = "${xwaylandSatellite} ${xwaylandSatelliteDisplay}";
          ExecStartPost = "${pkgs.bash}/bin/bash -c '${dbusUpdateActivationEnvironment} --systemd DISPLAY=${xwaylandSatelliteDisplay}; ${systemctl} --user set-environment DISPLAY=${xwaylandSatelliteDisplay}'";
          Restart = "on-failure";
          RestartSec = "2";
          Type = "notify";
        };
      };
    };

    programs.niri = {
      enable = true;
      package = pkgs.niri;
      settings = {
        # Nodes niri-flake can't express yet (niri fork features); niri merges
        # them into the generated config via include.
        includes = [ "${./focus-ring-anim.kdl}" ];
        input = {
          mod-key = mainMod;
          keyboard = {
            xkb = {
              layout = "us";
            };
          };
          touchpad = {
            click-method = "clickfinger";
            natural-scroll = true;
            tap = true;
          };
          warp-mouse-to-focus.enable = true;
        };
        clipboard.disable-primary = true;
        blur = {
          passes = 4;
          offset = 5.0;
          noise = 0.02;
          saturation = 2.0;
        };
        overview.backdrop-color = "#000000";
        spawn-at-startup = [
          {
            command = [
              systemctl
              "--user"
              "import-environment"
              "NIRI_SOCKET"
              "WAYLAND_DISPLAY"
              "XDG_CURRENT_DESKTOP"
            ];
          }
          {
            command = [
              dbusUpdateActivationEnvironment
              "--systemd"
              "NIRI_SOCKET"
              "WAYLAND_DISPLAY"
              "XDG_CURRENT_DESKTOP"
            ];
          }
          {
            command = [
              kanshictl
              "reload"
            ];
          }
        ];
        debug.honor-xdg-activation-with-invalid-serial = true;
        environment = {
          XDG_SESSION_DESKTOP = "niri";
          DISPLAY = xwaylandSatelliteDisplay;
          CLUTTER_BACKEND = "wayland";
          GDK_BACKEND = "wayland,x11,*";
          QT_AUTO_SCREEN_SCALE_FACTOR = "1";
          QT_QPA_PLATFORM = "wayland;xcb";
          NIXOS_OZONE_WL = "1";
          GDK_SCALE = "1.0";
          GDK_DPI_SCALE = "1.0";
          XCURSOR_SIZE = "32";
        };
        animations = {
          workspace-switch.kind.spring = {
            damping-ratio = 0.78;
            stiffness = 760;
            epsilon = 0.0001;
          };

          window-open = {
            kind.spring = {
              damping-ratio = 0.72;
              stiffness = 880;
              epsilon = 0.0001;
            };
          };

          window-close = {
            kind.spring = {
              damping-ratio = 0.68;
              stiffness = 720;
              epsilon = 0.0001;
            };
          };

          horizontal-view-movement.kind.spring = {
            damping-ratio = 0.80;
            stiffness = 720;
            epsilon = 0.0001;
          };

          window-movement.kind.spring = {
            damping-ratio = 0.78;
            stiffness = 680;
            epsilon = 0.0001;
          };

          config-notification-open-close.kind.spring = {
            damping-ratio = 0.65;
            stiffness = 923;
            epsilon = 0.001;
          };

          screenshot-ui-open.kind.easing = {
            duration-ms = 200;
            curve = "ease-out-quad";
          };

          overview-open-close.kind.spring = {
            damping-ratio = 0.80;
            stiffness = 840;
            epsilon = 0.0001;
          };
        };
        binds =
          let
            terminal = "xdg-terminal";
          in
          with config.lib.niri.actions;
          (lib.optionalAttrs (config.programs.niri.launcher != []) {
            # Launcher, a la Spotlight
            "${mainMod}+Space" = {
              action = spawn config.programs.niri.launcher;
              hotkey-overlay.title = "Open the application launcher";
            };
          })
          // (lib.optionalAttrs (config.programs.niri.workspacePicker != []) {
            "${mainMod}+R" = {
              action = spawn [ "${getExe workspaceRename}" ];
              hotkey-overlay.title = "Rename the current workspace";
            };
          })
          // {
            # Utilities
            "${mainMod}+${moveMod}+Slash" = {
              action.show-hotkey-overlay = [ ];
              hotkey-overlay.title = "Show this help overlay";
            };
            "${mainMod}+Escape" = {
              action = toggle-keyboard-shortcuts-inhibit;
              hotkey-overlay.title = "Toggle keyboard shortcut inhibiting";
            };
            "${mainMod}+${moveMod}+Escape" = {
              allow-inhibiting = false;
              action = spawn [
                (getExe pkgs.niri-input-portal)
                "--release"
              ];
              hotkey-overlay.title = "Release captured keyboard and pointer";
            };
            "Print" = {
              action.screenshot = [ ];
              hotkey-overlay.title = "Take a screenshot";
            };
            "${mainMod}+F" = {
              action = toggle-window-floating;
              hotkey-overlay.title = "Toggle window floating";
            };
            "${mainMod}+P" = {
              action = spawn [
                niri-float-sticky
                "-ipc"
                "toggle_sticky"
              ];
              hotkey-overlay.title = "Toggle floating window stickiness";
            };
            "${mainMod}+S" = {
              action.screenshot = [ ];
              hotkey-overlay.title = "Take a screenshot of a region";
            };
            "XF86AudioMute" = {
              action = spawn [
                "wpctl"
                "set-mute"
                "@DEFAULT_AUDIO_SINK@"
                "toggle"
              ];
              hotkey-overlay.title = "Toggle audio mute";
            };
            "XF86AudioLowerVolume" = {
              action = spawn [
                "wpctl"
                "set-volume"
                "-l"
                "1.4"
                "@DEFAULT_AUDIO_SINK@"
                "2%-"
              ];
              hotkey-overlay.title = "Lower volume";
            };
            "XF86AudioRaiseVolume" = {
              action = spawn [
                "wpctl"
                "set-volume"
                "-l"
                "1.4"
                "@DEFAULT_AUDIO_SINK@"
                "2%+"
              ];
              hotkey-overlay.title = "Raise volume";
            };
            "XF86AudioPrev" = {
              action = spawn [
                "playerctl"
                "previous"
              ];
              hotkey-overlay.title = "Previous track";
            };
            "XF86AudioPlay" = {
              action = spawn [
                "playerctl"
                "play-pause"
              ];
              hotkey-overlay.title = "Play/pause";
            };
            "xf86audioNext" = {
              action = spawn [
                "playerctl"
                "next"
              ];
              hotkey-overlay.title = "Next track";
            };
            "XF86MonBrightnessDown" = {
              action = spawn [
                "brightnessctl"
                "set"
                "2%-"
              ];
              hotkey-overlay.title = "Lower display brightness";
            };
            "XF86MonBrightnessUp" = {
              action = spawn [
                "brightnessctl"
                "set"
                "+2%"
              ];
              hotkey-overlay.title = "Raise display brightness";
            };
            "XF86AudioMedia" = {
              action = spawn [ terminal ];
              hotkey-overlay.title = "Open a terminal";
            };
            "XF86Assistant" = {
              action = spawn [ terminal ];
              hotkey-overlay.title = "Open a terminal";
            };
            # The `EC takes care of this on the Framework 13 AMD:
            # Display key sends Super+L, not XF86Display, for some reason
            # XF86RFKill is done for us
            # Session management
            "${mainMod}+0" = {
              action = spawn [
                "loginctl"
                "lock-session"
              ];
              hotkey-overlay.title = "Lock the session";
            };
            # Window/application management
            "${mainMod}+W" = {
              action = close-window;
              hotkey-overlay.title = "Close the focused window";
            };
            "${mainMod}+G" = {
              action = toggle-column-tabbed-display;
              hotkey-overlay.title = "Toggle tabbed column display";
            };
            # Navigate between windows and columns, Vi style
            # Window commands navigate tabs, no need for separate bindings
            "${mainMod}+Tab" = {
              action.focus-window-previous = [ ];
              hotkey-overlay.title = "Focus the previously focused window";
            };
            "${mainMod}+H" = {
              action = focus-column-left;
              hotkey-overlay.title = "Focus the column to the left";
            };
            "${mainMod}+J" = {
              action = focus-window-down;
              hotkey-overlay.title = "Focus the window below";
            };
            "${mainMod}+K" = {
              action = focus-window-up;
              hotkey-overlay.title = "Focus the window above";
            };
            "${mainMod}+L" = {
              action = focus-column-right;
              hotkey-overlay.title = "Focus the column to the right";
            };
            # Move windows, Vi style
            "${mainMod}+${moveMod}+H" = {
              action = move-column-left;
              hotkey-overlay.title = "Move the column left";
            };
            "${mainMod}+${moveMod}+J" = {
              action = move-window-down-or-to-workspace-down;
              hotkey-overlay.title = "Move the window down or to the workspace below";
            };
            "${mainMod}+${moveMod}+K" = {
              action = move-window-up-or-to-workspace-up;
              hotkey-overlay.title = "Move the window up or to the workspace above";
            };
            "${mainMod}+${moveMod}+L" = {
              action = move-column-right;
              hotkey-overlay.title = "Move the column right";
            };
            # Group windows
            "${mainMod}+${moveMod}+BracketLeft" = {
              action = consume-or-expel-window-left;
              hotkey-overlay.title = "Consume or expel the window to the left";
            };
            "${mainMod}+${moveMod}+BracketRight" = {
              action = consume-or-expel-window-right;
              hotkey-overlay.title = "Consume or expel the window to the right";
            };
            # Focus between monitors
            "${mainMod}+Ctrl+Tab" = {
              action = focus-monitor-next;
              hotkey-overlay.title = "Focus the next monitor";
            };
            # Shift column between monitors
            "${mainMod}+${moveMod}+Tab" = {
              action = move-column-to-monitor-next;
              hotkey-overlay.title = "Move the column to the next monitor";
            };
            # Shift workspace between monitors
            "${mainMod}+${spaceMod}+${moveMod}+Tab" = {
              action = move-workspace-to-monitor-next;
              hotkey-overlay.title = "Move the workspace to the next monitor";
            };
            # Space management
            "${mainMod}+${spaceMod}+${moveMod}+J" = {
              action = move-workspace-down;
              hotkey-overlay.title = "Move the workspace down";
            };
            "${mainMod}+${spaceMod}+${moveMod}+K" = {
              action = move-workspace-up;
              hotkey-overlay.title = "Move the workspace up";
            };
            # Space navigation
            "${mainMod}+${spaceMod}+Space" = {
              action = toggle-overview;
              hotkey-overlay.title = "Toggle the overview";
            };
            "${mainMod}+${spaceMod}+Tab" = {
              action = focus-workspace-previous;
              hotkey-overlay.title = "Focus the previously focused workspace";
            };
            "${mainMod}+${spaceMod}+J" = {
              action = focus-workspace-down;
              hotkey-overlay.title = "Focus the workspace below";
            };
            "${mainMod}+${spaceMod}+K" = {
              action = focus-workspace-up;
              hotkey-overlay.title = "Focus the workspace above";
            };
          }
          // lib.attrsets.listToAttrs (
            builtins.concatMap (
              i: with config.lib.niri.actions; [
                {
                  name = "${mainMod}+${toString i}";
                  value = {
                    action.focus-workspace = i;
                    hotkey-overlay.title = "Focus workspace ${toString i}";
                  };
                }
                # FIXME: use the action directly once niri-flake exposes move-column-to-workspace.
                {
                  name = "${mainMod}+${moveMod}+${toString i}";
                  value = {
                    action = spawn [
                      niri
                      "msg"
                      "action"
                      "move-column-to-workspace"
                      (toString i)
                    ];
                    hotkey-overlay.title = "Move the column to workspace ${toString i}";
                  };
                }
              ]
            ) (lib.range 1 9)
          );
        switch-events = with config.lib.niri.actions; {
          lid-close.action = spawn [
            "kanshictl"
            "switch"
            "peacehavenDockedClosed"
          ];
          lid-open.action = spawn [
            "kanshictl"
            "switch"
            "peacehavenDockedOpen"
          ];
        };
        prefer-no-csd = true;

        layout = {
          always-center-single-column = true;
          gaps = 6;
          struts = {
            left = 0;
            right = 0;
            top = 0;
            bottom = 0;
          };
          border.enable = false;
          focus-ring = {
            enable = true;
            width = 3;
            # Tokyo Night blue -> pink. Window-relative keeps the full colour
            # range on every ring (and makes gradient-spin visibly cycle).
            active.gradient = {
              from = "#7aa2f7";
              to = "#f7768e";
              angle = 135;
              relative-to = "window";
            };
            urgent.color = urgent-color;
          };
          shadow.enable = true;
          tab-indicator = {
            hide-when-single-tab = true;
            place-within-column = true;
            position = "left";
            gaps-between-tabs = 6.0;
            width = 16.0;
            corner-radius = 8.0;
            urgent.color = urgent-color;
          };
        };
        layer-rules = [
          {
            matches = [
              { namespace = "^notifications$"; }
            ];
            block-out-from = "screencast";
          }
          # Vicinae's launcher is a layer-shell surface (USE_LAYER_SHELL=1);
          # window-rules don't match it.
          {
            matches = [
              { namespace = "^vicinae$"; }
            ];
            background-effect = {
              blur = true;
              xray = false;
            };
          }
        ];
        window-rules = [
          {
            open-fullscreen = false;
            open-maximized = false;
            # open-maximized-to-edges = false;
            clip-to-geometry = true;
            draw-border-with-background = false;
            geometry-corner-radius = {
              top-left = 8.0;
              top-right = 8.0;
              bottom-left = 8.0;
              bottom-right = 8.0;
            };
          }
          # Let niri auto-float fixed-size 1Password prompts and Slack overlays.
          {
            excludes = [
              { app-id = "^com.onepassword.OnePassword$"; }
              { app-id = "^com.slack.Slack$"; }
            ];
            open-floating = false;
          }
          # Splash screens
          {
            matches = [
              {
                at-startup = true;
                is-floating = true;
              }
            ];
            open-focused = false;
          }
          # Messaging clients
          {
            matches = [
              { app-id = "^org.mozilla.Thunderbird$"; }
              { app-id = "^org.signal.Signal$"; }
              { app-id = "^org.telegram.desktop$"; }
              { app-id = "^discord$"; }
              { app-id = "^com.slack.Slack$"; }
              { title = "^WhatsApp Web$"; }
            ];
            block-out-from = "screen-capture";
          }
          # Password managers
          {
            matches = [
              { app-id = "^com.onepassword.OnePassword$"; }
              { app-id = "^Bitwarden$"; }
            ];
            block-out-from = "screen-capture";
          }
          # 1Password prompts use the bare title "1Password". The main window
          # may also have this title initially and match before its title changes.
          # Don't focus it: a prompt grabbing focus while a key is held (or when the
          # previous prompt closes mid-keypress) receives the stray Esc/Enter.
          {
            matches = [
              {
                app-id = "^com.onepassword.OnePassword$";
                title = "^1Password$";
              }
            ];
            open-focused = false;
          }
          # Slack changes the huddle preview title after opening.
          {
            matches = [
              {
                app-id = "^com.slack.Slack$";
                title = "^Slack – Huddle preview$";
              }
            ];
            open-floating = true;
          }
          # Slack's screen-sharing bar opens as a fixed-size floating window.
          {
            matches = [
              {
                app-id = "^com.slack.Slack$";
                title = "^Slack$";
              }
            ];
            open-focused = false;
            default-floating-position = {
              x = 0;
              y = 24;
              relative-to = "bottom";
            };
          }
          # Zoom auxiliary windows, excluding the main app and meeting window
          {
            matches = [ { app-id = "^(zoom|us.zoom.Zoom)$"; } ];
            excludes = [
              { title = "^Zoom Workplace($| - )"; }
              { title = "^Meeting$"; }
            ];
            open-floating = true;
            open-focused = false;
          }
          # Browser screen-sharing notification bars (Chromium/Chrome).
          # Their "Hide" button sends xdg_toplevel.set_minimized, which niri
          # does not implement, so park the bar under the top bar instead of
          # the centre of the screen.
          {
            matches = [
              { title = " is sharing (your screen|a window|a tab).*[.]$"; }
            ];
            open-floating = true;
            open-focused = false;
            block-out-from = "screencast";
            default-floating-position = {
              x = 0;
              y = 6;
              relative-to = "top";
            };
          }
          # PiP overlays
          {
            matches = [
              { title = "^Live Caption$"; }
              { title = "^Picture-in-Picture$"; }
              {
                app-id = "^google-chrome$";
                title = "^Meet – ";
              }
              {
                app-id = "^google-chrome$";
                title = "^Meet – .+ - Presentation window";
              }
            ];
            open-floating = true;
          }
          # Cast targets
          {
            matches = [
              {
                is-window-cast-target = true;
              }
            ];
            # focus-ring = {
            #   active-color = "#f38ba8";
            #   inactive-color = "#7d0d2d";
            # };
            # tab-indicator = {
            #   active-color = "#f38ba8";
            #   inactive-color = "#7d0d2d";
            # };
          }
          # Blur behind every window
          {
            matches = [
              {
                is-floating = false;
              }
            ];
            background-effect = {
              blur = true;
              xray = true;
            };
          }
          {
            matches = [
              {
                is-floating = true;
              }
            ];
            background-effect = {
              blur = true;
              xray = false;
            };
          }
          {
            matches = [
              { app-id = "^(zoom|us.zoom.Zoom)$"; title = "^annotate_toolbar$"; }
              { app-id = "^(zoom|us.zoom.Zoom)$"; title = "^meeting topbar popup$"; }
            ];
            background-effect.blur = false;
          }
          {
            matches = [
              { app-id = "^(zoom|us.zoom.Zoom)$"; title = "^annotate_toolbar$"; }
            ];
            shadow.enable = false;
          }
        ];
      };
    };

    # The upstream niri module writes config.kdl from `programs.niri.finalConfigFile`.
    # Its schema can't express the trackpoint scroll-factor (which we add
    # ourselves via package/niri/pr-4382.patch), so inject that node into the
    # generated input block.
    xdg.configFile.niri-config = lib.mkForce {
      target = "niri/config.kdl";
      source = pkgs.runCommand "niri-config.kdl" { } ''
        awk '
          /^[[:space:]]*mod-key "Super"/ {
            print "    trackpoint {"
            print "        scroll-factor 0.5"
            print "    }"
          }
          { print }
        ' ${config.programs.niri.finalConfigFile} > $out
      '';
    };

    programs.waybar.settings.mainBar = {
      modules-left = [
        "niri/workspaces"
        "niri/window"
      ];

      "niri/workspaces".format = "{index} {value}";
    };
  };
}
