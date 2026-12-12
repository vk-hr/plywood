# spicetify-nix builds a patched Spotify in the store, so Spotify cannot
# preview. It follows the pinned palette at rebuild.
{
  config,
  lib,
  options,
  pkgs,
  ...
}:
let
  cfg = config.programs.plywood;
  target = cfg.targets.spicetify;
  bare = lib.removePrefix "#";
  palette = lib.mapAttrs (_: bare) config.lib.plywood.palette;
  inherit (config.lib.plywood.semantic) hues;
  # Stylix's Spicetify slots, with hues so remaps reach Spotify.
  colors =
    lib.mapAttrs (_: key: palette.${key}) {
      text = "base05";
      subtext = "base05";
      main = "base00";
      main-elevated = "base02";
      highlight = "base02";
      highlight-elevated = "base03";
      sidebar = "base01";
      player = "base04";
      card = "base03";
      shadow = "base00";
      selected-row = "base04";
      button = "base04";
      button-active = "base04";
      button-disabled = "base03";
      tab-active = "base02";
      notification = "base02";
      misc = "base02";
    }
    // {
      notification-error = bare hues.red;
      equalizer = bare hues.green;
    };
in
{
  options.programs.plywood.targets.spicetify.enable = lib.mkOption {
    type = lib.types.bool;
    default = config.programs.spicetify.enable or false;
    defaultText = lib.literalExpression "config.programs.spicetify.enable";
    description = ''
      Theme Spotify through spicetify-nix with a theme named `plywood`.
      spicetify-nix builds Spotify in the store, so it follows the pinned
      theme at rebuild, not previews.
    '';
  };

  config = lib.mkIf (cfg.enable && target.enable) (
    lib.mkMerge [
      (lib.optionalAttrs (options ? programs.spicetify.theme) {
        programs.spicetify = {
          theme = lib.mkDefault {
            name = "plywood";
            src = pkgs.writeTextFile {
              name = "plywood-spicetify";
              destination = "/color.ini";
              text = ''
                [base]
                ${lib.concatStrings (lib.mapAttrsToList (slot: color: "${slot} = ${color}\n") colors)}'';
            };
          };
          colorScheme = lib.mkDefault "base";
        };
      })

      (lib.optionalAttrs (options ? stylix.targets.spicetify) (
        lib.mkIf cfg.stylix.enable { stylix.targets.spicetify.enable = lib.mkDefault false; }
      ))
    ]
  );
}
