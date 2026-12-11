{ config, pkgs, ... }:
let
  lldbDapRustcPrimer = "${config.xdg.configHome}/mitos/debug/lldb_dap_rustc_primer.py";
  pkillPrefix = if pkgs.stdenv.hostPlatform.isDarwin then "/usr" else pkgs.procps;
  onChange = "${pkillPrefix}/bin/pkill -USR1 -u $USER -x '(ms|\\.ms-wrapped)' || true";
  tomlFormat = pkgs.formats.toml { };

  languages = {
    language-server = {
      regal = {
        command = "regal";
      };
    };
    language = [
      {
        name = "rego";
        language-servers = [
          "regal"
          "regols"
        ];
      }
      {
        name = "rust";
        debugger = {
          name = "lldb-dap";
          transport = "stdio";
          command = "lldb-dap";
          templates = [
            {
              name = "binary";
              request = "launch";
              completion = [
                {
                  name = "binary";
                  completion = "filename";
                }
              ];
              args = {
                program = "{0}";
                initCommands = [
                  "command script import ${lldbDapRustcPrimer}"
                ];
              };
            }
          ];
        };
      }
    ];
  };

  settings = {
    theme = "local_tokyonight_storm";
    editor = {
      line-number = "relative";
      statusline.mode.color = true;

      cursor = {
        highlight-line = true;
        shape = {
          insert = "bar";
          normal = "block";
          select = "underline";
        };
      };

      file-picker.hidden = false;
      indent-guides.render = true;
      soft-wrap.enable = true;
    };
    keys.normal = {
      # Remap "goto x" commands to open in splits
      g =
        let
          gotoDefinitionKeys = {
            d = "goto_definition";
            D = "goto_declaration";
            f = "goto_file";
            i = "goto_implementation";
            y = "goto_type_definition";
          };
          gotoDefinitionSplitCmds = builtins.mapAttrs (
            key: value: [
              "split_down"
              "jump_view_up"
              value
            ]
          );
        in
        gotoDefinitionSplitCmds gotoDefinitionKeys;
    };
  };
in
{
  home.packages = [ pkgs.mitos ];

  home.sessionVariables = {
    EDITOR = "ms";
    VISUAL = "ms";
  };

  home.file."${lldbDapRustcPrimer}".source = ./.config/helix/debug/lldb_dap_rustc_primer.py;

  xdg.configFile = {
    "mitos/config.toml" = {
      inherit onChange;
      source = tomlFormat.generate "mitos-config.toml" settings;
    };
    "mitos/languages.toml" = {
      inherit onChange;
      source = tomlFormat.generate "mitos-languages.toml" languages;
    };
    "mitos/themes/local_tokyonight_storm.toml" = {
      inherit onChange;
      source = ./.config/helix/themes/local_tokyonight_storm.toml;
    };
  };

  xdg.mimeApps.defaultApplications =
    let
      app = "Mitos.desktop";
    in
    {
      "text/english" = app;
      "text/plain" = app;
      "text/x-makefile" = app;
      "text/x-c++hdr" = app;
      "text/x-c++src" = app;
      "text/x-chdr" = app;
      "text/x-csrc" = app;
      "text/x-java" = app;
      "text/x-moc" = app;
      "text/x-pascal" = app;
      "text/x-tcl" = app;
      "text/x-tex" = app;
      "application/x-shellscript" = app;
      "text/x-c" = app;
      "text/x-c++" = app;
    };
}
