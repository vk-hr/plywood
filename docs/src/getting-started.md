# Getting started

Plywood needs Nix with flakes and Home Manager. The NixOS module and Stylix
are optional.

## Add the flake input

```nix
{
  inputs.plywood = {
    url = "github:vk-hr/plywood";
    inputs.nixpkgs.follows = "nixpkgs";
  };
}
```

Import the Home Manager module:

```nix
home-manager.users.me.imports = [ inputs.plywood.homeManagerModules.default ];
```

## Declare your appearance

```nix
programs.plywood = {
  enable = true;
  appearance = {
    polarity = "dark";
    dark = "gruvbox-dark-hard";
    light = "gruvbox-light-hard";
  };
  # The state file in a writable checkout of this config.
  statePath = "/home/me/nixos-config/plywood/theme-state.json";
};
```

`statePath` must point into a checkout your user can write, not a
root-owned `/etc/nixos`. Its folder must exist: Plywood never creates it,
so a missing or unmounted checkout fails loudly. Git does not track empty
folders, so commit a `.gitkeep` there until the first pin:

```sh
mkdir -p ~/nixos-config/plywood
touch ~/nixos-config/plywood/.gitkeep
git -C ~/nixos-config add plywood/.gitkeep
```

Rebuild. Plywood themes every app it supports that you enable through
Home Manager (`programs.kitty`, `programs.btop`, `programs.zed-editor`,
...). See [Built-in targets](targets.md) for the list and for the few
targets you must enable yourself.

## Preview and pin

```sh
plywood scheme list              # schemes you can apply
plywood apply tokyo-night-dark   # preview one
plywood status                   # what is on screen
```

To keep the preview, pin it:

```sh
plywood pin
git -C ~/nixos-config add plywood/theme-state.json
```

Then point `stateFile` at the file, so the generation pins it:

```nix
programs.plywood.stateFile = ./plywood/theme-state.json;
```

Flakes ignore untracked files, so `git add` the state file once. After
that, each `plywood pin` shows up as a change in your repo, and the next
rebuild pins it.

## Next steps

- [How Plywood works](how-it-works.md): previews, pins, and what happens at
  switch and boot.
- [Fonts, icons, cursor, and opacity](appearance.md): preview fonts too.
- [NixOS module](nixos.md): share the settings with system-level Stylix.
