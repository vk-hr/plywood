{
  config,
  lib,
  options,
  ...
}:
let
  cfg = config.programs.plywood;
  target = cfg.targets.qt;
  qtScheme = "${config.xdg.configHome}/qt6ct/colors/plywood.conf";
  qt5Scheme = "${config.xdg.configHome}/qt5ct/colors/plywood.conf";
  fonts = config.lib.plywood.fonts;
  fontLine = font: ''"${font.name},${toString fonts.sizes.applications}"'';
  qtFonts = lib.filterAttrs (_: value: value != null) {
    fixed = if fonts ? monospace then fontLine fonts.monospace else null;
    general = if fonts ? sansSerif then fontLine fonts.sansSerif else null;
  };
  qtAppearance = {
    custom_palette = true;
    color_scheme_path = qtScheme;
  };
in
{
  options.programs.plywood.targets.qt.enable = lib.mkOption {
    type = lib.types.bool;
    default = config.submoduleSupport.enable;
    defaultText = lib.literalMD "true when Home Manager runs as a NixOS or nix-darwin module, as in Stylix";
    description = ''
      Render a qt6ct palette and select it for Qt 5 and Qt 6. Apps pick it
      up when they start. Style is Fusion: that is the accepted replacement
      for Kvantum, which ignores this palette. Fonts come from
      `lib.plywood.fonts`, not from Stylix.
    '';
  };

  config = lib.mkIf (cfg.enable && target.enable) (
    lib.mkMerge [
      {
        programs.plywood.internal.targets = [
          {
            name = "qt";
            output = "qt6ct-colors.conf";
          }
        ];
        qt.enable = lib.mkDefault true;
        qt.platformTheme.name = lib.mkDefault "qtct";
        # Fusion uses the qt6ct palette. Kvantum, Stylix's choice, does not.
        qt.style.name = lib.mkDefault "Fusion";
        qt.qt6ctSettings = {
          Appearance = qtAppearance;
          Fonts = qtFonts;
        };
        qt.qt5ctSettings = {
          Appearance = qtAppearance // {
            color_scheme_path = qt5Scheme;
          };
          Fonts = qtFonts;
        };
        xdg.configFile."qt6ct/colors/plywood.conf".source =
          config.lib.file.mkOutOfStoreSymlink "${cfg.renderedDir}/qt6ct-colors.conf";
        xdg.configFile."qt5ct/colors/plywood.conf".source =
          config.lib.file.mkOutOfStoreSymlink "${cfg.renderedDir}/qt6ct-colors.conf";
      }

      # Fonts come from `lib.plywood.fonts`. The icons target sets the icon
      # theme. Stylix's Qt target, which themes through Kvantum, stays off.
      (lib.optionalAttrs (options ? stylix) (
        lib.mkIf cfg.stylix.enable { stylix.targets.qt.enable = false; }
      ))
    ]
  );
}
