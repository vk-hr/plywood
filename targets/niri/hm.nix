{ config, lib, ... }:
let
  cfg = config.programs.plywood;
  target = cfg.targets.niri;
in
{
  options.programs.plywood.targets.niri.enable = lib.mkOption {
    type = lib.types.bool;
    default = false;
    description = ''
      Render `${cfg.renderedDir}/niri.kdl` with focus-ring and border
      colors. Add `include optional=true "<file>"` at the end of your
      niri config (niri >= 26.04); niri reloads it on change.
    '';
  };

  config = lib.mkIf (cfg.enable && target.enable) {
    programs.plywood.internal.targets = [
      {
        name = "niri";
        output = "niri.kdl";
      }
    ];
  };
}
