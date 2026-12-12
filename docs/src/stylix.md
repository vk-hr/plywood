# Stylix

Plywood works without [Stylix](https://github.com/nix-community/stylix).
When Stylix is imported, Plywood feeds it the pinned theme, and Stylix
keeps theming everything that cannot preview: Firefox, SDDM, Plymouth,
GRUB, and its many other targets.

`programs.plywood.stylix.enable` defaults to whether the Stylix module is
imported. When it is on, Plywood sets:

- `stylix.base16Scheme` and `stylix.polarity` from the pinned state (or the
  declared scheme without `stateFile`);
- `stylix.fonts.<role>`, `stylix.fonts.emoji`, and `stylix.fonts.sizes`
  from `programs.plywood.fonts`;
- `stylix.cursor`, `stylix.icons`, and `stylix.opacity` from Plywood's
  options;
- `stylix.targets.<app>.colors.enable = false` (or `enable = false`) for
  every app Plywood themes, so Stylix keeps their fonts and opacity but
  not their colors.

The target toggles are defaults, so you can turn a Stylix target back on.
The other options are normal-priority definitions: remove your own
`stylix.base16Scheme`, `stylix.polarity`, `stylix.fonts`, `stylix.cursor`,
`stylix.icons`, and `stylix.opacity`.

This needs a Stylix version whose targets use `mkTarget`.

## Without the modules

`plywood.lib.stylixFromState` turns a state file into Stylix color
settings, for setups that do not import Plywood's modules:

```nix
stylix = inputs.plywood.lib.stylixFromState ./plywood/theme-state.json // {
  enable = true;
};
```

It carries colors and polarity only: a state file names fonts, not
packages.
