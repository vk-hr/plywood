{
  config,
  lib,
  options,
  pkgs,
  ...
}:
let
  cfg = config.programs.plywood;
  target = cfg.targets.fontconfig;
  # `mkIf` still reads the keys of an attrset it guards, so this must not
  # touch `config.lib.plywood` when Plywood is off.
  pinned = if cfg.enable then removeAttrs config.lib.plywood.fonts [ "sizes" ] else { };

  # Generic family and template variable of each previewable role.
  roles = {
    monospace = {
      family = "monospace";
      variable = "font-monospace";
    };
    sansSerif = {
      family = "sans-serif";
      variable = "font-sans-serif";
    };
    serif = {
      family = "serif";
      variable = "font-serif";
    };
  };
  declaredRoles = lib.filterAttrs (role: _: cfg.fonts.${role} != null) roles;

  # Font variables exist only for declared roles, so the template is built
  # per config. Fontconfig reads user files (50-user.conf) before the
  # system and Home Manager defaults (52-*), and the first preferred
  # family wins, so the font on screen beats the pinned defaults.
  template = pkgs.writeText "plywood-fontconfig.conf.mustache" ''
    <?xml version="1.0"?>
    <!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">
    <!-- Rendered by Plywood: the fonts on screen. -->
    <fontconfig>
    ${
      lib.concatMapStrings (role: ''
        <alias binding="same">
          <family>${role.family}</family>
          <prefer><family>{{${role.variable}}}</family></prefer>
        </alias>
      '') (lib.attrValues declaredRoles)
    }</fontconfig>
  '';
in
{
  options.programs.plywood.targets.fontconfig.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = ''
      Make the declared fonts the fontconfig defaults for `monospace`,
      `sans-serif`, `serif`, and `emoji`. The pinned fonts are static
      defaults; a rendered `conf.d` file puts the fonts on screen first,
      so apps that start after a `font set` preview use them. Turns off
      Stylix's fontconfig target when all four are declared.
    '';
  };

  config = lib.mkIf (cfg.enable && target.enable) (
    lib.mkMerge [
      {
        fonts.fontconfig.defaultFonts = lib.mapAttrs (_: font: [ font.name ]) pinned;
      }

      (lib.mkIf (declaredRoles != { }) {
        programs.plywood.internal.targets = [
          {
            name = "fontconfig";
            output = "fontconfig.conf";
            template = "${template}";
            reload = [ ];
          }
        ];
        xdg.configFile."fontconfig/conf.d/10-plywood-fonts.conf".source =
          config.lib.file.mkOutOfStoreSymlink "${cfg.renderedDir}/fontconfig.conf";
      })

      # Stylix would add only the same names, unless a family is left to it.
      (lib.optionalAttrs (options ? stylix.targets.fontconfig) (
        lib.mkIf (lib.length (lib.attrNames pinned) == 4) {
          stylix.targets.fontconfig.enable = lib.mkDefault false;
        }
      ))
    ]
  );
}
