# Builds the `theme-switch` command with its themes baked in.
# themes: { <name> = { image = <path>; scheme = "<base24 scheme file name>"; }; }
{
  lib,
  runCommand,
  imagemagick,
  writeShellApplication,
  python3,
  coreutils,
  dconf,
  adw-gtk3,
  gnused,
  util-linux,
  matugen,
  awww,
  procps,
  schemes,
  themes,
  defaultTheme,
}:
let
  python = python3.withPackages (p: [ p.pyyaml ]);

  themeDir = runCommand "quickshell-themes" { } (
    ''
      mkdir $out
    ''
    + lib.concatStrings (
      lib.mapAttrsToList (
        name: theme:
        let
          scheme = "${schemes}/base24/${theme.scheme}.yaml";
        in
        ''
          if [ ! -e ${lib.escapeShellArg scheme} ]; then
            echo ${lib.escapeShellArg "theme ${name}: no base24 scheme named '${theme.scheme}'"} >&2
            exit 1
          fi
          ${python}/bin/python3 ${./scheme.py} ${
            lib.escapeShellArgs [
              scheme
              name
              "${theme.image}"
            ]
          } > $out/${lib.escapeShellArg name}.json
          # Uncompressed, because decoding a 4K JPEG on every switch takes longer than
          # everything else in it combined. Shrunk only if it more than covers 4K.
          ${imagemagick}/bin/magick ${lib.escapeShellArg "${theme.image}[0]"} -resize '3840x2160^>' \
            -depth 8 $out/${lib.escapeShellArg name}.ppm
        ''
      ) themes
    )
  );
in
writeShellApplication {
  name = "theme-switch";
  runtimeInputs = [
    coreutils
    dconf
    gnused
    util-linux
    matugen
    awww
    procps
  ];
  runtimeEnv = {
    THEMES = "${themeDir}";
    DEFAULT_THEME = defaultTheme;
    ADW_GTK3 = "${adw-gtk3}/share/themes";
    TEMPLATES = "${./templates}";
  };
  text = builtins.readFile ./theme-switch.sh;
  passthru = { inherit themeDir; };
}
