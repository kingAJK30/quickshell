{ schemes }:
{ config, lib, ... }:
let
  cfg = config.programs.quickshell;

  # Read here rather than through nix/theme/scheme.py: kernel parameters need
  # the colors while evaluating, before anything can be built.
  slots = lib.listToAttrs (
    lib.concatMap (
      line:
      let
        match = builtins.match ''[[:space:]]*(base[01][0-9A-F]):[[:space:]]*"#([0-9a-fA-F]{6})".*'' line;
      in
      lib.optional (match != null) (lib.nameValuePair (lib.head match) (lib.last match))
    ) (lib.splitString "\n" (builtins.readFile "${schemes}/base24/${cfg.consoleScheme}.yaml"))
  );
in
{
  options.programs.quickshell.consoleScheme = lib.mkOption {
    type = lib.types.nullOr lib.types.str;
    default = "kanagawa-dragon";
    description = ''
      base24 scheme for the text consoles, and so for text-mode login managers
      such as ly. Fixed, unlike the desktop's, so it should be neutral enough
      to sit next to any wallpaper. null keeps the kernel's colors.
    '';
  };

  config = {
    # Needed for the control center's Bluetooth toggle (services/Bluetooth.qml):
    # provides bluetoothd and the bluetoothctl binary it polls.
    hardware.bluetooth.enable = true;

    # ANSI order: black red green yellow blue magenta cyan white, then bright.
    console.colors = lib.mkIf (cfg.consoleScheme != null) (
      lib.mkDefault (
        map (slot: slots.${slot}) [
          "base00" "base08" "base0B" "base0A" "base0D" "base0E" "base0C" "base05"
          "base03" "base12" "base14" "base13" "base16" "base17" "base15" "base07"
        ]
      )
    );
  };
}
