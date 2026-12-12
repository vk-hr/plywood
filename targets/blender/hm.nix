{
  config,
  lib,
  pkgs,
  options,
  ...
}:
let
  cfg = config.programs.plywood;
  target = cfg.targets.blender;
  rendered = "${cfg.renderedDir}/blender.xml";
  # Point sizes, as in Stylix. Families are not part of the theme XML.
  # Inserted here so the built-in template does not require font-size
  # variables that a manifest may omit.
  template = pkgs.writeText "plywood-blender.xml.mustache" (
    lib.replaceStrings
      [ "</bpy>" ]
      [
        ''
          <ThemeStyle>
            <panel_title>
              <ThemeFontStyle
                points="{{font-size-desktop}}"
                character_weight="400"
                shadow="1"
                shadow_offset_x="0"
                shadow_offset_y="-1"
                shadow_alpha="0.15"
                shadow_value="1"
              ></ThemeFontStyle>
            </panel_title>
            <widget_label>
              <ThemeFontStyle
                points="{{font-size-popups}}"
                character_weight="400"
                shadow="3"
                shadow_offset_x="0"
                shadow_offset_y="-1"
                shadow_alpha="0.15"
                shadow_value="1"
              ></ThemeFontStyle>
            </widget_label>
            <widget>
              <ThemeFontStyle
                points="{{font-size-popups}}"
                character_weight="400"
                shadow="0"
                shadow_offset_x="0"
                shadow_offset_y="0"
                shadow_alpha="0.25"
                shadow_value="0"
              ></ThemeFontStyle>
            </widget>
          </ThemeStyle>
          </bpy>''
      ]
      (builtins.readFile ./blender.xml.mustache)
  );
  # Applies the rendered preset after startup. Newer Blender uses
  # wm.interface_theme_preset_set; older versions use script.execute_preset.
  startup = pkgs.writeText "plywood-blender.py" ''
    import bpy
    import os

    def apply():
        if bpy.app.background:
            return None
        path = "${rendered}"
        if not os.path.isfile(path):
            return None
        try:
            bpy.ops.wm.interface_theme_preset_set(
                filepath=path,
                menu_idname="USERPREF_MT_interface_theme_presets",
                force_reset=True,
            )
        except Exception:
            try:
                bpy.ops.script.execute_preset(
                    filepath=path,
                    menu_idname="USERPREF_MT_interface_theme_presets",
                )
            except Exception:
                pass
        return None

    bpy.app.timers.register(apply, first_interval=0.2)
  '';
  versions = [
    "3.0"
    "3.1"
    "3.2"
    "3.3"
    "3.4"
    "3.5"
    "3.6"
    "4.0"
    "4.1"
    "4.2"
    "4.3"
    "4.4"
    "4.5"
    "5.0"
    "5.1"
    "5.2"
  ];
  preset = version: {
    "blender/${version}/scripts/presets/interface_theme/Plywood.xml".source =
      config.lib.file.mkOutOfStoreSymlink rendered;
    "blender/${version}/scripts/startup/plywood.py".source = startup;
  };
in
{
  options.programs.plywood.targets.blender.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = ''
      Install a Blender interface theme named `Plywood`, including font point
      sizes, and select it at startup. Blender reads the theme when it
      starts. On by default, as in Stylix: the files are inert without
      Blender.
    '';
  };

  config = lib.mkIf (cfg.enable && target.enable) (
    lib.mkMerge [
      {
        programs.plywood.internal.targets = [
          {
            name = "blender";
            output = "blender.xml";
            template = "${template}";
          }
        ];
        xdg.configFile = lib.mkMerge (map preset versions);
      }

      (lib.optionalAttrs (options ? stylix) (
        lib.mkIf cfg.stylix.enable { stylix.targets.blender.enable = lib.mkDefault false; }
      ))
    ]
  );
}
