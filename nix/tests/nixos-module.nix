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
            icons = {
              package = pkgs.papirus-icon-theme;
              dark = "Papirus-Dark";
              light = "Papirus";
            };
            cursor = {
              name = "Bibata-Modern-Classic";
              package = pkgs.bibata-cursors;
              size = 24;
            };
            opacity.terminal = 0.9;
            fonts = {
              monospace = {
                name = "DejaVu Sans Mono";
                package = pkgs.dejavu_fonts;
              };
              sansSerif = {
                name = "DejaVu Sans";
                package = pkgs.dejavu_fonts;
              };
              serif = {
                name = "DejaVu Serif";
                package = pkgs.dejavu_fonts;
              };
              emoji = {
                name = "Noto Color Emoji";
                package = pkgs.noto-fonts-color-emoji;
              };
              sizes.popups = 9;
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

  # No Stylix and no pin: system targets use the declared scheme.
  declared =
    (nixpkgs.lib.nixosSystem {
      modules = [
        nixosModule
        {
          nixpkgs.hostPlatform = pkgs.stdenv.hostPlatform.system;
          boot.loader.grub.enable = false;
          fileSystems."/" = {
            device = "none";
            fsType = "tmpfs";
          };
          system.stateVersion = "25.11";
          programs.plywood = {
            enable = true;
            appearance.dark = "gruvbox-dark-hard";
          };
        }
      ];
    }).config;

  expectations = {
    "stylix gets the pinned polarity" = config.stylix.polarity == "light";
    "stylix gets the pinned scheme" = config.stylix.base16Scheme.slug == "gruvbox-light-hard";
    "the console follows the pinned scheme" = builtins.head config.console.colors == "f9f5d7";
    "the palette is exposed" = config.lib.plywood.palette.base00 == "#f9f5d7";
    "polarity is exposed" = config.lib.plywood.polarity == "light";
    "limine follows the pinned palette" =
      config.boot.loader.limine.style.graphicalTerminal.background == "f9f5d7"
      && config.boot.loader.limine.style.graphicalTerminal.foreground == "504945"
      && config.boot.loader.limine.style.backdrop == "f9f5d7";
    "limine branding follows the green hue" =
      config.boot.loader.limine.style.interface.brandingColor
      == lib.removePrefix "#" config.lib.plywood.semantic.hues.green;
    "stylix limine is off" = !config.stylix.targets.limine.enable;
    "limine follows the declared scheme without a pin" =
      declared.boot.loader.limine.style.backdrop == "1d2021"
      && declared.boot.loader.limine.style.interface.brandingColor == "b8bb26";
    "the console follows the declared scheme without a pin" =
      builtins.head declared.console.colors == "1d2021";
    "chromium policies follow the pinned background" =
      config.programs.chromium.enable
      && config.programs.chromium.extraOpts.BrowserThemeColor == "#f9f5d7";
    "stylix chromium is off" = !config.stylix.targets.chromium.enable;
    "stylix gets the pinned font" = config.stylix.fonts.monospace.name == "Liberation Mono";
    "home manager gets the appearance" = home.programs.plywood.appearance.dark == "gruvbox-dark-hard";
    "home manager pins the same state" = home.programs.plywood.stateFile == ./theme-state.json;
    "home manager gets the fonts" = home.programs.plywood.fonts.monospace.name == "DejaVu Sans Mono";
    "home manager stylix agrees" = home.stylix.fonts.monospace.name == "Liberation Mono";
    "semantic colors follow the pinned palette" = config.lib.plywood.semantic.border == "#d5c4a1";
    "home manager gets the remaps" = home.programs.plywood.semantic.border == "base02";
    "home manager semantic colors agree" = home.lib.plywood.semantic == config.lib.plywood.semantic;
    "the pinned font is installed" = lib.elem pkgs.liberation_ttf config.fonts.packages;
    "the emoji font is installed" = lib.elem pkgs.noto-fonts-color-emoji config.fonts.packages;
    "fontconfig defaults to the pinned font" =
      config.fonts.fontconfig.defaultFonts.monospace == [ "Liberation Mono" ];
    "fontconfig defaults to the emoji font" =
      config.fonts.fontconfig.defaultFonts.emoji == [ "Noto Color Emoji" ];
    "stylix fontconfig is off when every family is declared" = !config.stylix.targets.fontconfig.enable;
    "stylix gets the emoji font" = config.stylix.fonts.emoji.name == "Noto Color Emoji";
    "stylix gets the sizes" = config.stylix.fonts.sizes.popups == 9;
    "pinned fonts are exposed" = config.lib.plywood.fonts.monospace.name == "Liberation Mono";
    "home manager gets the sizes" = home.programs.plywood.fonts.sizes.popups == 9;
    "stylix gets the cursor" = config.stylix.cursor.name == "Bibata-Modern-Classic";
    "the cursor is installed" = lib.elem pkgs.bibata-cursors config.environment.systemPackages;
    "the cursor sets the session variables" =
      config.environment.variables.XCURSOR_THEME == "Bibata-Modern-Classic"
      && config.environment.variables.XCURSOR_SIZE == "24";
    "stylix gets the icons" = config.stylix.icons.light == "Papirus";
    "home manager gets the icons" = home.gtk.iconTheme.name == "Papirus";
    "stylix gets the opacity" = config.stylix.opacity.terminal == 0.9;
    "home manager gets the opacity" = home.stylix.opacity.terminal == 0.9;
    "home manager gets the cursor" = home.home.pointerCursor.name == "Bibata-Modern-Classic";
    "home manager gets the emoji font" = home.stylix.fonts.emoji.name == "Noto Color Emoji";
  };
  failed = lib.attrNames (lib.filterAttrs (_: ok: !ok) expectations);
in
assert lib.assertMsg (failed == [ ]) "nixos-module: failed: ${lib.concatStringsSep ", " failed}";
pkgs.runCommand "plywood-nixos-module" { } "touch $out"
