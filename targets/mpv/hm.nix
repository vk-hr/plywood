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
    default = false;
    description = ''
      Theme mpv colors, and the OSD and subtitle fonts when `fonts.sansSerif`
      is set. Includes `${cfg.renderedDir}/mpv.conf`. mpv reads it at startup.
      Does not install mpv.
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
        # The package may already be installed. Enabling the module writes
        # the include; `package = null` does not add a second mpv.
        programs.mpv.enable = lib.mkDefault true;
        programs.mpv.package = lib.mkDefault null;
        programs.mpv.includes = [ "${cfg.renderedDir}/mpv.conf" ];
      }

      (lib.optionalAttrs (options ? stylix) (
        lib.mkIf cfg.stylix.enable { stylix.targets.mpv.enable = lib.mkDefault false; }
      ))
    ]
  );
}
