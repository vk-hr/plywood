{
  config,
  lib,
  options,
  ...
}:
let
  cfg = config.programs.plywood;
  target = cfg.targets.helium;
  extension = "${cfg.renderedDir}/helium";
  hasHelium = options.programs ? helium;
in
{
  options.programs.plywood.targets.helium.enable = lib.mkOption {
    type = lib.types.bool;
    default = false;
    description = ''
      Render a Chromium theme extension and, when `programs.helium` is
      enabled, load it with `--load-extension`. The extension's colors follow
      the polarity on screen. Web content still follows the portal
      color-scheme. A running browser reads the extension at startup, so a
      preview applies on the next start, not live. Opt in: the Helium module
      is not part of nixpkgs.
    '';
  };

  config = lib.mkIf (cfg.enable && target.enable) (
    lib.mkMerge [
      {
        programs.plywood.internal.targets = [
          {
            name = "helium";
            output = "helium/manifest.json";
          }
        ];
      }

      (lib.optionalAttrs hasHelium (
        lib.mkIf config.programs.helium.enable {
          programs.helium.flags = [ "--load-extension=${extension}" ];
        }
      ))

      # Chromium is a NixOS Stylix target, so the option is absent in a
      # Home Manager evaluation. Mentioning it still fails that evaluation.
      (lib.optionalAttrs (options ? stylix && options.stylix.targets ? chromium) (
        lib.mkIf cfg.stylix.enable { stylix.targets.chromium.enable = lib.mkDefault false; }
      ))
    ]
  );
}
