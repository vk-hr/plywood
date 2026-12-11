{
  config,
  lib,
  options,
  ...
}:
let
  cfg = config.programs.plywood;
  target = cfg.targets.starship;
  starship = config.programs.starship;
  color = name: "#{{${name}-hex}}";
  palette = lib.genAttrs (map (i: "base" + lib.fixedWidthString 2 "0" (lib.toHexString i)) (
    lib.range 0 23
  )) color;
in
{
  options.programs.plywood.targets.starship.enable = lib.mkOption {
    type = lib.types.bool;
    default = config.programs.starship.enable;
    defaultText = lib.literalExpression "config.programs.starship.enable";
    description = ''
      Theme Starship with a palette named `plywood`. `STARSHIP_CONFIG`
      points at the rendered copy of the generated `starship.toml`, which
      Starship reads at every prompt.
    '';
  };

  config = lib.mkIf (cfg.enable && target.enable) (
    lib.mkMerge [
      {
        # Starship ignores palette names with capitals, so keys are lowercase.
        programs.starship.settings = {
          palette = lib.mkDefault "plywood";
          palettes.plywood = lib.mapAttrs' (key: lib.nameValuePair (lib.toLower key)) palette // {
            black = color "base00";
            bright-black = color "base03";
            white = color "base05";
            bright-white = color "base07";
            red = color "hue-red";
            orange = color "hue-orange";
            yellow = color "hue-yellow";
            green = color "hue-green";
            cyan = color "hue-cyan";
            blue = color "hue-blue";
            magenta = color "hue-purple";
            purple = color "hue-purple";
            brown = color "hue-brown";
            bright-red = color "base12";
            bright-yellow = color "base13";
            bright-green = color "base14";
            bright-cyan = color "base15";
            bright-blue = color "base16";
            bright-magenta = color "base17";
            bright-purple = color "base17";
            accent = color "accent";
          };
        };
        # The generated file, with the palette as variables, is the
        # template. Starship reads the rendered copy instead.
        programs.plywood.internal.targets = [
          {
            name = "starship";
            output = "starship.toml";
            template = "${config.home.file.${starship.configPath}.source}";
            reload = [ ];
          }
        ];
        home.sessionVariables.STARSHIP_CONFIG = lib.mkForce "${cfg.renderedDir}/starship.toml";
      }

      (lib.optionalAttrs (options ? stylix) (
        lib.mkIf cfg.stylix.enable { stylix.targets.starship.colors.enable = lib.mkDefault false; }
      ))
    ]
  );
}
