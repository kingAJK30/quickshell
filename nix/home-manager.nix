{ self, schemes }:
{ config, lib, pkgs, ... }:
let
  cfg = config.programs.quickshell;
  themed = cfg.themes != { };
  inherit (config.wayland.windowManager) sway;
  theme-switch = pkgs.callPackage ./theme {
    inherit schemes;
    inherit (cfg) themes defaultTheme;
  };
  # Tray icons and their menus ask for icons by name, and without a theme there are
  # none (shell.qml selects this one). Adwaita has only the symbolic icons, and
  # doesn't look for the rest in its legacy half by itself.
  iconTheme = pkgs.writeTextDir "share/icons/quickshell/index.theme" ''
    [Icon Theme]
    Name=quickshell
    Comment=Both halves of Adwaita
    Inherits=Adwaita,AdwaitaLegacy
    Hidden=true
  '';
  font = default: description: lib.mkOption {
    type = lib.types.either lib.types.str lib.types.int;
    inherit default description;
  };
in
{
  imports = [ ./apps.nix ];

  options.programs.quickshell = {
    fonts = {
      mono = font "JetBrainsMono Nerd Font Mono" "Font for the bar and terminal.";
      sans = font "Sans" "Font for GTK and Qt apps. \"Sans\" follows fontconfig's default.";
      size = font 10 "Point size in the bar.";
      terminalSize = font 12 "Point size in foot.";
      appSize = font 12 "Point size in GTK and Qt apps.";
    };

    ollamaChatModel = lib.mkOption {
      type = lib.types.str;
      default = "qwen3:8b";
      description = "Ollama model used by the dynamic island's ask-ollama mode.";
    };

    theme = lib.mkOption {
      type = lib.types.attrs;
      default = { };
      description = ''
        Fixed wallpaper and colors for the bar, written to theme.json in the
        shape services/Theme.qml expects. Not needed when `themes` is set.
      '';
    };

    themes = lib.mkOption {
      default = { };
      description = ''
        Wallpapers and the color scheme each one brings along, switched at
        runtime with the island's wallpaper mode or `theme-switch <name>`.
        Setting any also runs awww-daemon, which then owns the wallpaper,
        and themes the apps listed in nix/apps.nix. Don't combine with Stylix.
      '';
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            image = lib.mkOption {
              type = lib.types.path;
              description = "Wallpaper, a still image. Stored decoded as well, about 25 MB each at 4K.";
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
      pkgs.grim
      pkgs.wl-clipboard
      pkgs.adwaita-icon-theme
      pkgs.adwaita-icon-theme-legacy
      iconTheme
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
    systemd.user.services.awww = lib.mkIf themed (
      lib.mkMerge [
        { Service.ExecStartPost = "-${lib.getExe theme-switch} --restore"; }

        # NixOS reaches graphical-session.target before sway has set
        # WAYLAND_DISPLAY, and the unit is then skipped for the whole session.
        # sway starts its own target only once that is set.
        (lib.mkIf (sway.enable && sway.systemd.enable) {
          Install.WantedBy = lib.mkForce [ "sway-session.target" ];
          Unit.After = lib.mkForce [ "sway-session.target" ];
          Unit.PartOf = lib.mkForce [ "sway-session.target" ];
        })
      ]
    );

    wayland.windowManager.sway.config.startup = lib.mkIf config.wayland.windowManager.sway.enable [
      { command = "${pkgs.quickshell}/bin/quickshell"; }
    ];

    xdg.configFile = {
      "quickshell/components".source = "${self}/components";
      "quickshell/modules".source = "${self}/modules";
      "quickshell/services".source = "${self}/services";
      "quickshell/shell.qml".source = "${self}/shell.qml";

      "quickshell/theme.json".text = builtins.toJSON (
        { fonts = { inherit (cfg.fonts) mono size; }; } // cfg.theme
      );
      "quickshell/ask.json".text = builtins.toJSON { model = config.programs.quickshell.ollamaChatModel; };
    };
  };
}
