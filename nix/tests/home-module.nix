# Evaluates the Home Manager module with and without Stylix, checks the
# generated options, and runs `plywood` against the generated manifests.
{
  pkgs,
  home-manager,
  stylix,
  homeModule,
  plywood,
}:
let
  inherit (pkgs) lib;

  evalHome =
    modules:
    (home-manager.lib.homeManagerConfiguration {
      inherit pkgs;
      modules = [
        homeModule
        {
          home = {
            username = "test";
            homeDirectory = "/home/test";
            stateVersion = "25.11";
          };
          programs.kitty.enable = true;
          programs.btop.enable = true;
          programs.plywood = {
            enable = true;
            statePath = "/home/test/config/plywood/theme-state.json";
            appearance = {
              dark = "gruvbox-dark-hard";
              light = "gruvbox-light-hard";
            };
          };
        }
      ]
      ++ modules;
    }).config;

  plain = evalHome [ ];
  styled = evalHome [
    stylix.homeModules.stylix
    {
      stylix.enable = true;
      stylix.enableReleaseChecks = false;
      programs.plywood.stateFile = ./theme-state.json;
    }
  ];
  autoPin = evalHome [ { programs.plywood.autoPin = true; } ];
  # What the NixOS module sets for each user.
  submodule = evalHome [ { submoduleSupport.enable = true; } ];

  manifest = config: config.xdg.configFile."plywood/manifest.json".source;
  activation = config: config.home.activation.plywood.data;

  expectations = {
    "kitty includes the rendered file" =
      lib.hasInfix "include /home/test/.cache/plywood/rendered/kitty.conf" plain.programs.kitty.extraConfig;
    "btop uses the plywood theme" = plain.programs.btop.settings.color_theme == "plywood";
    "activation resets" = lib.hasInfix " reset; then" (activation plain);
    "autoPin activation applies" = lib.hasInfix " apply; then" (activation autoPin);
    "standalone applies at login" = plain.systemd.user.services ? plywood-login;
    "NixOS module skips the login service" = !(submodule.systemd.user.services ? plywood-login);
    "stylix is off without its module" = !plain.programs.plywood.stylix.enable;
    "stylix gets the pinned polarity" = styled.stylix.polarity == "light";
    "stylix gets the pinned scheme" = styled.stylix.base16Scheme.slug == "gruvbox-light-hard";
    "stylix kitty colors are off" = !styled.stylix.targets.kitty.colors.enable;
    "stylix btop colors are off" = !styled.stylix.targets.btop.colors.enable;
    "stylix includes no kitty theme" =
      !lib.hasInfix "include /nix/store" styled.programs.kitty.extraConfig;
  };
  failed = lib.attrNames (lib.filterAttrs (_: ok: !ok) expectations);
in
assert lib.assertMsg (failed == [ ]) "home-module: failed: ${lib.concatStringsSep ", " failed}";
pkgs.runCommand "plywood-home-module" { } ''
  plywood=${lib.getExe plywood}
  $plywood --manifest ${manifest plain} target list
  $plywood --manifest ${manifest plain} status | grep -q 'source:   declared appearance'
  $plywood --manifest ${manifest styled} status | grep -q 'scheme:   gruvbox-light-hard'
  $plywood --manifest ${manifest styled} status | grep -q 'source:   pinned by this generation'
  touch $out
''
