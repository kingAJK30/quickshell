{ self, schemes }:
{ config, lib, pkgs, ... }:
{
  options.programs.quickshell = {
    ollamaChatModel = lib.mkOption {
      type = lib.types.str;
      default = "qwen3:8b";
      description = "Ollama model used by the dynamic island's ask-ollama mode.";
    };

    theme = lib.mkOption {
      type = lib.types.attrs;
      default = { };
      description = ''
        Theme values written to theme.json (wallpaper, colors, fonts) —
        shape matches services/Theme.qml's expectations.
      '';
    };

    themes = lib.mkOption {
      default = { };
      description = ''
        Wallpapers and the color scheme each one brings along, switched at
        runtime with `theme-switch <name>`. Setting any installs that command.
      '';
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            image = lib.mkOption {
              type = lib.types.path;
              description = "Wallpaper image.";
            };
            scheme = lib.mkOption {
              type = lib.types.str;
              example = "tomorrow-night";
              description = "File name, without .yaml, of a base24 scheme from tinted-theming/schemes.";
            };
          };
        }
      );
    };
  };

  config = {
    home.packages = [
      pkgs.quickshell
      pkgs.curl
      pkgs.cava
    ]
    ++ lib.optional (config.programs.quickshell.themes != { }) (
      pkgs.callPackage ./theme {
        inherit schemes;
        inherit (config.programs.quickshell) themes;
      }
    );

    wayland.windowManager.sway.config.startup = lib.mkIf config.wayland.windowManager.sway.enable [
      { command = "${pkgs.quickshell}/bin/quickshell"; }
    ];

    xdg.configFile = {
      "quickshell/components".source = "${self}/components";
      "quickshell/modules".source = "${self}/modules";
      "quickshell/services".source = "${self}/services";
      "quickshell/shell.qml".source = "${self}/shell.qml";

      "quickshell/theme.json".text = builtins.toJSON config.programs.quickshell.theme;
      "quickshell/ask.json".text = builtins.toJSON { model = config.programs.quickshell.ollamaChatModel; };
    };
  };
}
