{ config, lib, ... }:
let
  cfg = config.programs.plywood;
in
{
  options.programs.plywood.targets.cursor.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = ''
      Install the `cursor` theme system-wide and set `XCURSOR_THEME` and
      `XCURSOR_SIZE`, for system targets such as the greeter.
    '';
  };

  config = lib.mkIf (cfg.enable && cfg.targets.cursor.enable && cfg.cursor != null) {
    environment.systemPackages = [ cfg.cursor.package ];
    # Defaults, as in Home Manager, so a user's own values win.
    environment.variables = {
      XCURSOR_THEME = lib.mkDefault cfg.cursor.name;
      XCURSOR_SIZE = lib.mkDefault (toString cfg.cursor.size);
    };
  };
}
