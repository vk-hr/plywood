{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.plywood;
  target = cfg.targets.lazydocker;
  color = name: "#{{${name}-hex}}";
  # As in Home Manager's lazydocker module.
  configDir =
    if pkgs.stdenv.hostPlatform.isDarwin && !config.xdg.enable then
      "Library/Application Support/jesseduffield"
    else
      config.xdg.configHome;
  file = "${configDir}/lazydocker/config.yml";
in
{
  options.programs.plywood.targets.lazydocker.enable = lib.mkOption {
    type = lib.types.bool;
    default = (config.programs.lazydocker or { enable = false; }).enable;
    defaultText = lib.literalExpression "config.programs.lazydocker.enable";
    description = ''
      Theme lazydocker's borders. Its `config.yml` links to a rendered copy
      of `programs.lazydocker.settings`, which lazydocker reads at startup.
    '';
  };

  config = lib.mkIf (cfg.enable && target.enable) {
    programs.lazydocker.settings.gui.theme = {
      activeBorderColor = [
        (color "accent")
        "bold"
      ];
      inactiveBorderColor = [ (color "selection") ];
    };
    programs.plywood.internal.targets = [
      {
        name = "lazydocker";
        output = "lazydocker.yml";
        template = "${(pkgs.formats.yaml { }).generate "plywood-lazydocker.yml.mustache"
          config.programs.lazydocker.settings
        }";
        reload = [ ];
      }
    ];
    home.file.${file}.source = lib.mkForce (
      config.lib.file.mkOutOfStoreSymlink "${cfg.renderedDir}/lazydocker.yml"
    );
  };
}
