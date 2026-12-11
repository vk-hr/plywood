{
  config,
  lib,
  options,
  ...
}:
let
  cfg = config.programs.plywood;
  target = cfg.targets.gtk;
  gtkImport = ''@import url("${cfg.renderedDir}/gtk.css");'';
in
{
  options.programs.plywood.targets.gtk = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = cfg.fonts.sansSerif != null;
      defaultText = lib.literalExpression "config.programs.plywood.fonts.sansSerif != null";
      description = ''
        Set the GTK UI font (`org.gnome.desktop.interface` `font-name`)
        through dconf. Needs `fonts.sansSerif`.
      '';
    };
    colors.enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Theme GTK 3 and GTK 4 colors, and set the portal color-scheme and
        the libadwaita accent through dconf. The CSS applies when an app
        starts. Polarity and the named accent update live.
      '';
    };
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        assertions = [
          {
            assertion = target.enable -> cfg.fonts.sansSerif != null;
            message = "programs.plywood.targets.gtk needs programs.plywood.fonts.sansSerif.";
          }
        ];
      }

      (lib.mkIf target.enable {
        programs.plywood.internal.targets = [
          {
            name = "gtk-font";
            output = "gtk-font.txt";
          }
        ];
      })

      (lib.mkIf target.colors.enable {
        programs.plywood.internal.targets = [
          {
            name = "gtk";
            output = "gtk.css";
          }
          {
            name = "gtk-scheme";
            output = "gtk-scheme.txt";
          }
          {
            name = "gtk-accent";
            output = "gtk-accent.txt";
          }
        ];
      })

      # Stylix owns gtk.css when its module is imported, and ignores
      # gtk.extraCss. The `options ? stylix` check has to sit in
      # optionalAttrs, or defining `stylix` recurses.
      (lib.optionalAttrs (options ? stylix) (
        lib.mkIf (target.colors.enable && cfg.stylix.enable) {
          stylix.targets.gtk.extraCss = gtkImport;
        }
      ))
      (lib.mkIf (target.colors.enable && !(cfg.stylix.enable && options ? stylix)) {
        gtk.enable = lib.mkDefault true;
        gtk.gtk3.extraCss = gtkImport;
        gtk.gtk4.extraCss = gtkImport;
      })
    ]
  );
}
