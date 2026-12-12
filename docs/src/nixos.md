# NixOS module

The NixOS module themes system-level apps from the pinned theme: the
console, the Limine boot loader, fontconfig defaults, the cursor, and
system-level Stylix (greeter, Plymouth, and other Stylix targets). These
change at rebuild; they cannot preview.

Import `plywood.nixosModules.default` and declare the shared settings
there:

```nix
programs.plywood = {
  enable = true;
  appearance = {
    dark = "gruvbox-dark-hard";
    light = "gruvbox-light-hard";
  };
  stateFile = ./plywood/theme-state.json;
  fonts.monospace = { name = "JetBrainsMono Nerd Font"; package = pkgs.nerd-fonts.jetbrains-mono; };
};
```

It takes `appearance`, `stateFile`, `schemeDirs`, `cursor`, `icons`,
`opacity`, `fonts`, and `semantic`, as in Home Manager, plus
`stylix.enable`, `targets.fontconfig.enable`, `targets.cursor.enable`, and
`homeManager.shareSettings`.

## Sharing settings with Home Manager

With Home Manager as a NixOS module and `homeManager.shareSettings` on
(the default), each user that imports the Home Manager module gets these
eight options as defaults. The user then only sets what is per user:

```nix
home-manager.users.me = {
  imports = [ inputs.plywood.homeManagerModules.default ];
  programs.plywood = {
    enable = true;
    statePath = "/home/me/nixos-config/plywood/theme-state.json";
  };
};
```

A user's own value replaces the shared one. Lists such as
`fonts.candidates` do not merge.

## System targets

| Target     | What it sets                                                    |
| ---------- | --------------------------------------------------------------- |
| console    | `console.colors`, in the order Stylix uses                      |
| Limine     | `boot.loader.limine.style` colors, with Stylix's slots          |
| fontconfig | `fonts.fontconfig.defaultFonts` and `fonts.packages`            |
| cursor     | installs the cursor and sets `XCURSOR_THEME` and `XCURSOR_SIZE` |

All of them are defaults, so your own explicit settings win. With
`stylix.enable`, Plywood turns off Stylix's Limine target, and its
fontconfig target once all three font roles and `emoji` are declared, so
Stylix's defaults fill any family left out. Stylix's
console target sets `console.colors` at normal priority, so turn it off
yourself (`stylix.targets.console.enable = false`) to use Plywood's.

`config.lib.plywood.palette`, `.semantic`, and `.fonts` work here too, for
system apps configured in Nix.
