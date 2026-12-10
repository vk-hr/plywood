{ lib }:
rec {
  # A parsed Plywood state file as a `stylix.base16Scheme` attrset.
  # base16.nix accepts `slug`, `scheme`, `author`, and the palette keys,
  # including Base24's `base10`..`base17`.
  stylixScheme =
    state:
    {
      slug = state.scheme;
      scheme = state.name;
      inherit (state) author;
    }
    // state.palette;

  # Stylix settings from a state file, for NixOS-level Stylix (static targets):
  #   stylix = plywood.lib.stylixFromState ./plywood/theme-state.json // { enable = true; };
  stylixFromState =
    path:
    let
      state = lib.importJSON path;
    in
    {
      base16Scheme = stylixScheme state;
      inherit (state) polarity;
    };
}
