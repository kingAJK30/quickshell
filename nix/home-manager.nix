{ self, schemes }:
{ config, lib, pkgs, ... }:
let
  cfg = config.programs.quickshell;
  themed = cfg.themes != { };
  theme-switch = pkgs.callPackage ./theme {
    inherit schemes;
    inherit (cfg) themes defaultTheme;
  };
in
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
        runtime with the island's wallpaper mode or `theme-switch <name>`.
        Setting any also runs awww-daemon, which then owns the wallpaper.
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

    defaultTheme = lib.mkOption {
      type = lib.types.str;
      default = lib.head (lib.attrNames cfg.themes);
      defaultText = lib.literalMD "the alphabetically first theme";
      description = "Theme used until one has been chosen.";
    };
  };

  config = {
    home.packages = [
      pkgs.quickshell
      pkgs.curl
      pkgs.cava
    ]
    ++ lib.optional themed theme-switch;

    assertions = lib.optional themed {
      assertion = cfg.themes ? ${cfg.defaultTheme};
      message = "programs.quickshell.defaultTheme: no theme named '${cfg.defaultTheme}'";
    };

    # Writes the theme files before any app that includes them starts, and
    # refreshes them when a rebuild changes a template or scheme.
    home.activation.renderTheme = lib.mkIf themed (
      lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        run ${lib.getExe theme-switch} --render
      ''
    );

    services.awww.enable = lib.mkIf themed true;
    # "-": a missing wallpaper is no reason to stop the daemon.
    systemd.user.services.awww = lib.mkIf themed {
      Service.ExecStartPost = "-${lib.getExe theme-switch} --restore";
    };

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
