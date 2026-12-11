{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.plywood;
  target = cfg.targets.niri;
  withCursor = cfg.targets.cursor.enable && cfg.cursor != null;

  # The cursor is static, so Nix writes it into the template. niri merges
  # `cursor` sections across includes, and sets `XCURSOR_*` for the apps
  # it spawns.
  template = pkgs.writeText "plywood-niri.kdl.mustache" ''
    ${lib.removeSuffix "\n" (builtins.readFile ./niri.kdl.mustache)}
    cursor {
        xcursor-theme ${builtins.toJSON cfg.cursor.name}
        xcursor-size ${toString cfg.cursor.size}
    }
  '';
in
{
  options.programs.plywood.targets.niri.enable = lib.mkOption {
    type = lib.types.bool;
    default = false;
    description = ''
      Render `${cfg.renderedDir}/niri-layout.kdl` (focus-ring off, border
      on; include it before the main config, in place of Stylix's
      `stylix.kdl`) and `${cfg.renderedDir}/niri.kdl` with focus-ring and
      border colors, and the `cursor` when set. Add `include optional=true
      "<niri.kdl>"` at the end of your niri config (niri >= 26.04); niri
      reloads included files on change.
    '';
  };

  config = lib.mkIf (cfg.enable && target.enable) {
    programs.plywood.internal.targets = [
      {
        name = "niri-layout";
        output = "niri-layout.kdl";
      }
      (
        {
          name = "niri";
          output = "niri.kdl";
        }
        // lib.optionalAttrs withCursor { template = "${template}"; }
      )
    ];
  };
}
