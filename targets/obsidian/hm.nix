{
  config,
  lib,
  options,
  ...
}:
let
  cfg = config.programs.plywood;
  target = cfg.targets.obsidian;
  obsidian = config.programs.obsidian or { };
  enabledVaults = lib.filter (vault: vault.enable) (lib.attrValues (obsidian.vaults or { }));
  snippets = map (vault: "${vault}/.obsidian/snippets/plywood.css") target.vaults;
in
{
  options.programs.plywood.targets.obsidian = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = obsidian.enable or false;
      defaultText = lib.literalExpression "config.programs.obsidian.enable";
      description = ''
        Install a live Plywood CSS snippet and enable it in Home Manager
        vaults. In other vaults, enable `plywood` once under Settings →
        Appearance → CSS snippets.
      '';
    };

    vaults = lib.mkOption {
      type = lib.types.listOf (
        lib.types.addCheck lib.types.str (
          path: path != "" && !lib.hasPrefix "/" path && !lib.elem ".." (lib.splitString "/" path)
        )
      );
      default = map (vault: vault.target) enabledVaults;
      defaultText = lib.literalMD "the paths of enabled `programs.obsidian.vaults`";
      example = [ "Documents/Notes" ];
      description = "Vault paths relative to the home directory. An empty list only renders obsidian.css.";
    };
  };

  # Apply after Home Manager resolves each vault's defaults and overrides.
  # When cssSnippets is set it takes precedence over enabledCssSnippets.
  options.programs.obsidian.vaults = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule (
        { config, ... }:
        let
          selected =
            cfg.enable
            && target.enable
            && obsidian.enable
            && config.enable
            && lib.elem config.target target.vaults;
        in
        {
          options.settings.appearance = lib.mkOption {
            apply =
              appearance:
              if !selected || config.settings.cssSnippets != null then
                appearance
              else
                (if appearance == null then { } else appearance)
                // {
                  enabledCssSnippets = lib.unique ((appearance.enabledCssSnippets or [ ]) ++ [ "plywood" ]);
                };
          };
          options.settings.cssSnippets = lib.mkOption {
            apply =
              entries:
              if !selected || entries == null || lib.any (entry: entry.name == "plywood") entries then
                entries
              else
                entries
                ++ [
                  {
                    name = "plywood";
                    enable = true;
                    # home.file supplies the live symlink instead of static CSS.
                    source = null;
                    text = "";
                  }
                ];
          };
        }
      )
    );
  };

  config = lib.mkIf (cfg.enable && target.enable) (
    lib.mkMerge [
      {
        programs.plywood.internal.targets = [
          {
            name = "obsidian";
            output = "obsidian.css";
            # Obsidian watches the snippets directory. Replacing the rendered
            # file elsewhere leaves the directory entry unchanged.
            reload = lib.optionals (snippets != [ ]) (
              [
                "touch"
                "-ch"
                "--"
              ]
              ++ map (path: "${config.home.homeDirectory}/${path}") snippets
            );
          }
        ];
        home.file = lib.genAttrs snippets (_: {
          source = config.lib.file.mkOutOfStoreSymlink "${cfg.renderedDir}/obsidian.css";
        });
      }

      (lib.optionalAttrs (options ? stylix.targets.obsidian) (
        lib.mkIf cfg.stylix.enable {
          stylix.targets.obsidian.colors.enable = lib.mkDefault false;
        }
      ))
    ]
  );
}
