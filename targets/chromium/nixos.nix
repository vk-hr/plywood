# Chromium cannot preview. The policy follows the pinned palette at rebuild.
# Chromium, Chrome, Brave, and Helium read /etc/chromium/policies.
{
  config,
  lib,
  options,
  ...
}:
let
  cfg = config.programs.plywood;
  target = cfg.targets.chromium;
in
{
  options.programs.plywood.targets.chromium.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = ''
      Set the Chromium `BrowserThemeColor` policy to the pinned background.
      This enables Chromium policies without installing a browser. Chromium,
      Chrome, Brave, and Helium read the same policy directory. The color
      changes at rebuild, not on preview. Turn this off to keep the browser's
      own theme picker.
    '';
  };

  config = lib.mkIf (cfg.enable && target.enable) (
    lib.mkMerge [
      {
        # Policies take negligible space, so this stays on without a browser
        # package. An explicit `programs.chromium.enable = false` still wins.
        programs.chromium.enable = lib.mkDefault true;
        programs.chromium.extraOpts.BrowserThemeColor = config.lib.plywood.palette.base00;
      }

      (lib.optionalAttrs (options ? stylix && options.stylix.targets ? chromium) (
        lib.mkIf cfg.stylix.enable { stylix.targets.chromium.enable = lib.mkDefault false; }
      ))
    ]
  );
}
