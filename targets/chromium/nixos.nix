# Stylix's Chromium target sets the BrowserThemeColor policy, which would
# override the theme extension from the Home Manager target.
{
  config,
  lib,
  options,
  ...
}:
let
  cfg = config.programs.plywood;
in
{
  config = lib.optionalAttrs (options ? stylix && options.stylix.targets ? chromium) (
    lib.mkIf (cfg.enable && cfg.stylix.enable) { stylix.targets.chromium.enable = lib.mkDefault false; }
  );
}
