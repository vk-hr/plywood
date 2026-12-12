# A theme extension: Chromium-based browsers load it with --load-extension
# and read it at startup. Google Chrome ignores the flag.
{
  config,
  lib,
  options,
  ...
}:
let
  cfg = config.programs.plywood;
  target = cfg.targets.chromium;
  flag = "--load-extension=${cfg.renderedDir}/chromium";

  # Home Manager's browsers that take `commandLineArgs` and honor the flag.
  browsers = lib.filter (name: options.programs ? ${name}) [
    "chromium"
    "brave"
    "vivaldi"
  ];
  enabled = lib.any (name: config.programs.${name}.enable) browsers;
  # Helium's module is not in Home Manager; it takes `flags`.
  hasHelium = options.programs ? helium;
  helium = hasHelium && config.programs.helium.enable;
in
{
  options.programs.plywood.targets.chromium.enable = lib.mkOption {
    type = lib.types.bool;
    default = enabled || helium;
    defaultText = lib.literalMD "whether Chromium, Brave, Vivaldi, or Helium is enabled";
    description = ''
      Render a Chromium theme extension and load it with `--load-extension`
      in `programs.{chromium,brave,vivaldi,helium}`. A browser reads it at
      startup, so a preview applies on the next start. Chromium accepts one
      `--load-extension` flag, so a browser that loads other unpacked
      extensions needs them listed in the same flag. A `BrowserThemeColor`
      policy overrides the extension.
    '';
  };

  config = lib.mkIf (cfg.enable && target.enable) (
    lib.mkMerge (
      [
        {
          programs.plywood.internal.targets = [
            {
              name = "chromium";
              output = "chromium/manifest.json";
            }
          ];
        }
      ]
      # `commandLineArgs` needs a package to wrap.
      ++ map (
        name:
        let
          browser = config.programs.${name};
        in
        {
          programs.${name}.commandLineArgs = lib.mkIf (browser.enable && browser.package != null) [ flag ];
        }
      ) browsers
      ++ lib.optional hasHelium {
        programs.helium.flags = lib.mkIf config.programs.helium.enable [ flag ];
      }
    )
  );
}
