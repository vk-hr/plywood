# Plywood

Plywood adds live theme switching to NixOS and Home Manager.

You declare your appearance in Nix, as you would with
[Stylix](https://github.com/nix-community/stylix). Each generation pins a
theme. At runtime you preview other schemes, polarities, accents, and
fonts, and running apps pick them up without a rebuild. When you like a
preview, `plywood pin` writes it to your config repo. The next rebuild
pins it in the new generation.

```sh
plywood apply catppuccin-mocha   # preview a scheme
plywood polarity toggle          # switch to your light scheme
plywood accent set purple        # change the accent hue
plywood pin                      # keep it; the next rebuild pins it
plywood reset                    # or go back to the pinned theme
```

## Why

NixOS theming is split into two worlds:

- **Build time.** Stylix has deep NixOS and Home Manager integration and a
  clean Base16/Base24 model. Every theme change needs a rebuild, though,
  and running apps do not reload.
- **Runtime.** Tools such as [matugen](https://github.com/InioX/matugen),
  [wallust](https://codeberg.org/explosion-mental/wallust),
  [pywal](https://github.com/dylanaraps/pywal), and
  [tinted-theming](https://github.com/tinted-theming) switch themes fast.
  On Home Manager they fight read-only `/nix/store` links, so users wire
  `mkOutOfStoreSymlink`, includes, and reload scripts by hand.

Plywood joins the two. Home Manager wires each app once to a mutable file
in `~/.cache/plywood/rendered/`. The `plywood` CLI renders those files from
the theme on screen and tells running apps to reload. The pinned theme
lives in your repo and in each generation, so rolling back a generation
rolls back the theme.

## What you get

- Schemes from the [tinted-theming gallery](https://github.com/tinted-theming/schemes),
  the same Base16 and Base24 schemes Stylix uses.
- Previews of scheme, polarity, accent, fonts, and wallpaper path, with no
  rebuild.
- About 30 built-in targets: terminals, editors, shells, GTK, Qt, niri, and
  more. Each one picks the best reload method its app supports.
- Semantic colors (`background`, `border`, `accent`, `error`, ...) that you
  can remap once for every scheme.
- Custom targets from your own Mustache templates.
- Optional Stylix integration: Plywood feeds the pinned theme to Stylix,
  and Stylix keeps theming everything that cannot preview.
- A small daemon with a JSON IPC protocol, so bars, launchers, and desktop
  shells can change the theme and follow changes.

## Status

Plywood is young. It runs daily on the author's machines, but its options
and formats may still change.
