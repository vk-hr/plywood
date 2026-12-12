{
  config,
  lib,
  pkgs,
  options,
  ...
}:
let
  cfg = config.programs.plywood;
  target = cfg.targets.mpv;
  # Fonts are only in the template when the role is declared. The variable
  # does not exist otherwise, and an unknown variable fails the render.
  template = pkgs.writeText "plywood-mpv.conf.mustache" ''
    ${lib.removeSuffix "\n" (builtins.readFile ./mpv.conf.mustache)}
    osd-font={{font-sans-serif}}
    sub-font={{font-sans-serif}}
  '';
in
{
  options.programs.plywood.targets.mpv.enable = lib.mkOption {
    type = lib.types.bool;
    default = config.programs.mpv.enable;
    defaultText = lib.literalExpression "config.programs.mpv.enable";
    description = ''
      Theme mpv colors, and the OSD and subtitle fonts when `fonts.sansSerif`
      is set. Includes `${cfg.renderedDir}/mpv.conf` through `programs.mpv`.
      mpv reads it at startup.
    '';
  };

  config = lib.mkIf (cfg.enable && target.enable) (
    lib.mkMerge [
      {
        programs.plywood.internal.targets = [
          (
            {
              name = "mpv";
              output = "mpv.conf";
            }
            // lib.optionalAttrs (cfg.fonts.sansSerif != null) { template = "${template}"; }
          )
        ];
        warnings = lib.optional (!config.programs.mpv.enable) ''
          programs.plywood.targets.mpv is on, but programs.mpv is off, so
          mpv does not include the rendered config. Enable programs.mpv (with
          `package = null` if mpv comes from elsewhere).
        '';
        programs.mpv.includes = [ "${cfg.renderedDir}/mpv.conf" ];
      }

      (lib.optionalAttrs (options ? stylix) (
        lib.mkIf cfg.stylix.enable { stylix.targets.mpv.enable = lib.mkDefault false; }
      ))
    ]
  );
}
