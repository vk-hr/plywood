{ config, lib, ... }:
let
  cfg = config.programs.plywood;
in
{
  options.programs.plywood.targets.cursor.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = ''
      Set `home.pointerCursor` from `cursor`, with its GTK and X11 settings
      and the `XCURSOR_*` session variables, and add the cursor to the
      rendered `niri.kdl`. The definitions are defaults, so Stylix's own
      (with the same values) take over when it is imported.
    '';
  };

  config = lib.mkIf (cfg.enable && cfg.targets.cursor.enable && cfg.cursor != null) {
    home.pointerCursor = {
      enable = lib.mkDefault true;
      name = lib.mkDefault cfg.cursor.name;
      package = lib.mkDefault cfg.cursor.package;
      size = lib.mkDefault cfg.cursor.size;
      gtk.enable = lib.mkDefault true;
      x11.enable = lib.mkDefault true;
    };
  };
}
