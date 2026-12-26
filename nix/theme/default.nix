# Builds the `theme-switch` command with its themes baked in.
# themes: { <name> = { image = <path>; scheme = "<base24 scheme file name>"; }; }
{
  lib,
  runCommand,
  writeShellApplication,
  python3,
  matugen,
  awww,
  procps,
  schemes,
  themes,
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
        ''
      ) themes
    )
  );
in
writeShellApplication {
  name = "theme-switch";
  runtimeInputs = [
    matugen
    awww
    procps
  ];
  runtimeEnv = {
    THEMES = "${themeDir}";
    TEMPLATES = "${./templates}";
  };
  text = builtins.readFile ./theme-switch.sh;
  passthru = { inherit themeDir; };
}
