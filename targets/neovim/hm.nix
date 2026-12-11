{ config, lib, ... }:
let
  cfg = config.programs.plywood;
in
{
  options.programs.plywood.targets.neovim.enable = lib.mkOption {
    type = lib.types.bool;
    default = false;
    description = ''
      Render `${cfg.renderedDir}/neovim.json`: the palette with `#`, the
      shape a wrapped Neovim config takes as `stylixColors`. Neovim has no
      theme-reload signal whose default action is not to terminate, so
      Plywood does not signal it. A config that reads this file at startup,
      or watches it and re-applies colors, follows previews. Opt in.
    '';
  };

  config = lib.mkIf (cfg.enable && cfg.targets.neovim.enable) {
    programs.plywood.internal.targets = [
      {
        name = "neovim";
        output = "neovim.json";
        reload = [ ];
      }
    ];
  };
}
