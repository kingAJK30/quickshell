{
  description = "Quickshell dynamic-island bar — QML plus the NixOS/home-manager modules that wire it up, imported as a flake input by nix-refactor.";

  # The schemes behind https://tinted-theming.github.io/tinted-gallery/
  inputs.schemes = {
    url = "github:tinted-theming/schemes";
    flake = false;
  };

  outputs =
    { self, schemes, ... }:
    {
      nixosModules.default = import ./nix/nixos.nix { inherit schemes; };
      homeManagerModules.default = import ./nix/home-manager.nix { inherit self schemes; };
    };
}
