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
    default = false;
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

      # Disabling Stylix's Qt target also drops its font and icon lines.
      # Copy those across so only the palette changes hands.
      (lib.optionalAttrs (options ? stylix) (
        lib.mkIf cfg.stylix.enable {
          qt.qt6ctSettings = {
            # The icons target sets it from Plywood's `icons` instead.
            Appearance.icon_theme = lib.mkIf (cfg.icons == null || !cfg.targets.icons.enable) (
              if config.stylix.polarity == "dark" then config.stylix.icons.dark else config.stylix.icons.light
            );
            # Fonts are set above from `lib.plywood.fonts`. Stylix is not read.
          };
          stylix.targets.qt.enable = false;
        }
      ))
    ]
  );
}
