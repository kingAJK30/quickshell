# Points each app at the file theme-switch renders for it. Every block only
# applies if that app is enabled, and everything here only if themes are set.
#
# Apps that already draw with the terminal's 16 colors (yazi, starship, gdu)
# need nothing: they follow foot.
{ config, lib, pkgs, ... }:
let
  cfg = config.programs.quickshell;
  inherit (cfg) fonts;
  themeFile = name: "${config.xdg.stateHome}/theme/${name}";

  # The Fusion style draws from the palette alone, so one color file is enough.
  qtct = ''
    [Appearance]
    style=Fusion
    custom_palette=true
    color_scheme_path=${themeFile "qtct.conf"}
    standard_dialogs=default

    [Fonts]
    fixed="${fonts.mono},${toString fonts.appSize}"
    general="${fonts.sans},${toString fonts.appSize}"
  '';
in
{
  config = lib.mkIf (cfg.themes != { }) (
    lib.mkMerge [
      (lib.mkIf config.wayland.windowManager.sway.enable {
        # Last in the file, so these win over home-manager's default colors.
        wayland.windowManager.sway.extraConfig = lib.mkAfter "include ${themeFile "sway.conf"}";
      })

      (lib.mkIf config.programs.foot.enable {
        programs.foot.settings.main = {
          include = themeFile "foot.ini";
          font = lib.mkDefault "${fonts.mono}:size=${toString fonts.terminalSize}";
        };
      })

      (lib.mkIf config.programs.neovim.enable {
        programs.neovim.plugins = [
          {
            plugin = pkgs.vimPlugins.mini-nvim;
            type = "lua";
            config = ''
              do
                local dir, file = "${themeFile ""}", "nvim.lua"
                pcall(dofile, dir .. file)
                -- Watches the directory: theme-switch replaces the file, which
                -- would leave a watch on the file itself pointing at the old one.
                local watcher = vim.uv.new_fs_event()
                if watcher then
                  watcher:start(dir, {}, vim.schedule_wrap(function(_, changed)
                    if changed == file and pcall(dofile, dir .. file) then
                      vim.api.nvim_exec_autocmds("ColorScheme", {})
                    end
                  end))
                end
              end
            '';
          }
        ];
      })

      (lib.mkIf config.programs.rofi.enable {
        programs.rofi = {
          theme = themeFile "rofi.rasi";
          font = lib.mkDefault "${fonts.mono} ${toString fonts.size}";
        };
      })

      (lib.mkIf config.programs.zathura.enable {
        programs.zathura.extraConfig = "include ${themeFile "zathurarc"}";
      })

      (lib.mkIf config.programs.fzf.enable {
        # fzf's default colors assume a dark terminal; these are the terminal's own.
        programs.fzf.defaultOptions = [ "--color=16" ];
      })

      {
        # No gtk.theme: it would pin the light or dark variant on every rebuild.
        # theme-switch sets that through dconf instead.
        home.packages = [ pkgs.adw-gtk3 ];
        gtk = {
          enable = true;
          font = {
            name = fonts.sans;
            size = fonts.appSize;
          };
          gtk3.extraCss = ''@import url("file://${themeFile "gtk.css"}");'';
          gtk4.extraCss = ''
            @import url("file://${pkgs.adw-gtk3}/share/themes/adw-gtk3/gtk-4.0/gtk.css");
            @import url("file://${themeFile "gtk.css"}");
          '';
        };

        qt = {
          enable = true;
          platformTheme.name = "qtct";
        };
        xdg.configFile."qt5ct/qt5ct.conf".text = qtct;
        xdg.configFile."qt6ct/qt6ct.conf".text = qtct;
      }
    ]
  );
}
