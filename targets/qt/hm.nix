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
in
{
  options.programs.plywood.targets.qt.enable = lib.mkOption {
    type = lib.types.bool;
    default = false;
    description = ''
      Render a qt6ct palette and select it. Qt apps pick it up when they
      start. Turns off Stylix's Qt target, which themes Qt through Kvantum
      instead.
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
        qt.qt6ctSettings.Appearance = {
          custom_palette = true;
          color_scheme_path = qtScheme;
        };
        xdg.configFile."qt6ct/colors/plywood.conf".source =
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
            Fonts = lib.filterAttrs (_: value: value != null) {
              fixed =
                if config.stylix.fonts.monospace == null then
                  null
                else
                  ''"${config.stylix.fonts.monospace.name},${toString config.stylix.fonts.sizes.applications}"'';
              general =
                if config.stylix.fonts.sansSerif == null then
                  null
                else
                  ''"${config.stylix.fonts.sansSerif.name},${toString config.stylix.fonts.sizes.applications}"'';
            };
          };
          stylix.targets.qt.enable = false;
        }
      ))
    ]
  );
}
