{
  config,
  lib,
  options,
  ...
}:
let
  cfg = config.programs.plywood;
  style = config.lib.file.mkOutOfStoreSymlink "${cfg.renderedDir}/gtksourceview.xml";
  versions = [
    "2.0"
    "3.0"
    "4"
    "5"
  ];
in
{
  options.programs.plywood.targets.gtksourceview.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = ''
      Install a GtkSourceView style named `plywood` for versions 2, 3, 4,
      and 5. Apps that select that style read it at startup. Installing the
      file does not change an app's selected style.
    '';
  };

  config = lib.mkIf (cfg.enable && cfg.targets.gtksourceview.enable) (
    lib.mkMerge [
      {
        programs.plywood.internal.targets = [
          {
            name = "gtksourceview";
            output = "gtksourceview.xml";
          }
        ];
        xdg.dataFile =
          lib.genAttrs (map (version: "gtksourceview-${version}/styles/plywood.xml") versions)
            (_: {
              source = style;
            });
      }

      (lib.optionalAttrs (options ? stylix) (
        lib.mkIf cfg.stylix.enable { stylix.targets.gtksourceview.enable = lib.mkDefault false; }
      ))
    ]
  );
}
