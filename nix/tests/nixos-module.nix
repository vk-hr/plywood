# Evaluates the NixOS module with Stylix and Home Manager: the pinned state
# reaches NixOS-level Stylix (and so the console), and Home Manager users get
# the shared settings.
{
  pkgs,
  nixpkgs,
  home-manager,
  stylix,
  nixosModule,
  homeModule,
}:
let
  inherit (pkgs) lib;

  config =
    (nixpkgs.lib.nixosSystem {
      modules = [
        stylix.nixosModules.stylix
        home-manager.nixosModules.home-manager
        nixosModule
        {
          nixpkgs.hostPlatform = pkgs.stdenv.hostPlatform.system;
          boot.loader.grub.enable = false;
          fileSystems."/" = {
            device = "none";
            fsType = "tmpfs";
          };
          system.stateVersion = "25.11";

          stylix.enable = true;
          stylix.enableReleaseChecks = false;
          stylix.targets.console.enable = true;

          programs.plywood = {
            enable = true;
            # Pins gruvbox-light-hard and "Liberation Mono" for monospace.
            stateFile = ./theme-state.json;
            appearance = {
              dark = "gruvbox-dark-hard";
              light = "gruvbox-light-hard";
            };
            semantic.border = "base02";
            fonts = {
              monospace = {
                name = "DejaVu Sans Mono";
                package = pkgs.dejavu_fonts;
              };
              candidates = [
                {
                  name = "Liberation Mono";
                  package = pkgs.liberation_ttf;
                }
              ];
            };
          };

          users.users.test.isNormalUser = true;
          home-manager.useGlobalPkgs = true;
          home-manager.users.test = {
            imports = [ homeModule ];
            home.stateVersion = "25.11";
            programs.plywood = {
              enable = true;
              statePath = "/home/test/config/plywood/theme-state.json";
            };
          };
        }
      ];
    }).config;
  home = config.home-manager.users.test;

  expectations = {
    "stylix gets the pinned polarity" = config.stylix.polarity == "light";
    "stylix gets the pinned scheme" = config.stylix.base16Scheme.slug == "gruvbox-light-hard";
    "the console follows the pinned scheme" = builtins.head config.console.colors == "f9f5d7";
    "stylix gets the pinned font" = config.stylix.fonts.monospace.name == "Liberation Mono";
    "home manager gets the appearance" = home.programs.plywood.appearance.dark == "gruvbox-dark-hard";
    "home manager pins the same state" = home.programs.plywood.stateFile == ./theme-state.json;
    "home manager gets the fonts" = home.programs.plywood.fonts.monospace.name == "DejaVu Sans Mono";
    "home manager stylix agrees" = home.stylix.fonts.monospace.name == "Liberation Mono";
    "semantic colors follow the pinned palette" = config.lib.plywood.semantic.border == "#d5c4a1";
    "home manager gets the remaps" = home.programs.plywood.semantic.border == "base02";
    "home manager semantic colors agree" = home.lib.plywood.semantic == config.lib.plywood.semantic;
  };
  failed = lib.attrNames (lib.filterAttrs (_: ok: !ok) expectations);
in
assert lib.assertMsg (failed == [ ]) "nixos-module: failed: ${lib.concatStringsSep ", " failed}";
pkgs.runCommand "plywood-nixos-module" { } "touch $out"
