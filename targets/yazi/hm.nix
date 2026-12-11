{
  config,
  lib,
  pkgs,
  options,
  ...
}:
let
  cfg = config.programs.plywood;
  target = cfg.targets.yazi;
  # Placeholders. The generated theme.toml is the template; Plywood fills
  # them at apply time. Indicator matches the laptop config: selection
  # (base02) and bold.
  fg = name: "#{{${name}-hex}}";
  mkFg = name: {
    fg = fg name;
  };
  mkBg = name: {
    bg = fg name;
  };
  mkBoth = fgName: bgName: {
    fg = fg fgName;
    bg = fg bgName;
  };
  theme = {
    mgr = {
      cwd = mkFg "hue-cyan";
      find_keyword = mkFg "hue-green" // {
        bold = true;
      };
      find_position = mkFg "hue-purple";
      marker_selected = mkBoth "hue-yellow" "hue-yellow";
      marker_copied = mkBoth "hue-green" "hue-green";
      marker_cut = mkBoth "hue-red" "hue-red";
      border_style = mkFg "foreground-alt";
      count_copied = mkBoth "background" "hue-green";
      count_cut = mkBoth "background" "hue-red";
      count_selected = mkBoth "background" "hue-yellow";
    };
    indicator = rec {
      current = mkBg "selection" // {
        bold = true;
      };
      preview = current;
    };
    tabs = {
      active = mkBoth "background" "hue-blue" // {
        bold = true;
      };
      inactive = mkBoth "hue-blue" "background-alt";
    };
    mode = {
      normal_main = mkBoth "background" "hue-blue" // {
        bold = true;
      };
      normal_alt = mkBoth "hue-blue" "background";
      select_main = mkBoth "background" "hue-green" // {
        bold = true;
      };
      select_alt = mkBoth "hue-green" "background";
      unset_main = mkBoth "background" "hue-brown" // {
        bold = true;
      };
      unset_alt = mkBoth "hue-brown" "background";
    };
    status = {
      progress_label = mkBoth "foreground" "background";
      progress_normal = mkBoth "foreground" "background";
      progress_error = mkBoth "hue-red" "background";
      perm_type = mkFg "hue-blue";
      perm_read = mkFg "hue-yellow";
      perm_write = mkFg "hue-red";
      perm_exec = mkFg "hue-green";
      perm_sep = mkFg "hue-cyan";
    };
    pick = {
      border = mkFg "hue-blue";
      active = mkFg "hue-purple";
      inactive = mkFg "foreground";
    };
    input = {
      border = mkFg "hue-blue";
      title = mkFg "foreground";
      value = mkFg "foreground";
      selected = mkBg "border";
    };
    completion = {
      border = mkFg "hue-blue";
      active = mkBoth "hue-purple" "border";
      inactive = mkFg "foreground";
    };
    tasks = {
      border = mkFg "hue-blue";
      title = mkFg "foreground";
      hovered = mkBoth "foreground" "border";
    };
    which = {
      mask = mkBg "selection";
      cand = mkFg "hue-cyan";
      rest = mkFg "hue-brown";
      desc = mkFg "foreground";
      separator_style = mkFg "foreground-alt";
    };
    help = {
      on = mkFg "hue-purple";
      run = mkFg "hue-cyan";
      desc = mkFg "foreground";
      hovered = mkBoth "foreground" "border";
      footer = mkFg "foreground";
    };
  };
in
{
  options.programs.plywood.targets.yazi.enable = lib.mkOption {
    type = lib.types.bool;
    default = (config.programs.yazi or { enable = false; }).enable;
    defaultText = lib.literalExpression "config.programs.yazi.enable";
    description = ''
      Theme Yazi, including the indicator (selection, bold). Yazi reads
      `theme.toml` when it starts. A preview applies to the next start.
    '';
  };

  config = lib.mkIf (cfg.enable && target.enable) (
    lib.mkMerge [
      {
        programs.yazi.theme = theme;
        programs.plywood.internal.targets = [
          {
            name = "yazi";
            output = "yazi.toml";
            template = "${(pkgs.formats.toml { }).generate "plywood-yazi.toml" config.programs.yazi.theme}";
            reload = [ ];
          }
        ];
        xdg.configFile."yazi/theme.toml".source = lib.mkForce (
          config.lib.file.mkOutOfStoreSymlink "${cfg.renderedDir}/yazi.toml"
        );
      }
      (lib.optionalAttrs (options ? stylix) (
        lib.mkIf cfg.stylix.enable { stylix.targets.yazi.colors.enable = lib.mkDefault false; }
      ))
    ]
  );
}
