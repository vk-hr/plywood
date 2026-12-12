# Credits

Plywood stands on the work of these projects.

## Foundations

- **[Stylix](https://github.com/nix-community/stylix).** The model Plywood
  builds on: declared Base16 theming across NixOS and Home Manager.
  Plywood copies its `autoEnable` behavior, its option shapes for fonts,
  cursor, icons, and opacity, and the palette slots of many of its
  targets, including the console and Limine. Stylix still themes
  everything that cannot preview.
- **[tinted-theming](https://github.com/tinted-theming)**, which continues
  Chris Kempson's [Base16](https://github.com/chriskempson/base16). Plywood
  uses its [scheme gallery](https://github.com/tinted-theming/schemes), the
  Base16 and Base24 specs, and the builder's template variable names.
  The Zed theme comes from
  [tinted-zed](https://github.com/tinted-theming/tinted-zed) (MIT).
- **[Home Manager](https://github.com/nix-community/home-manager)** and
  **[nixpkgs](https://github.com/NixOS/nixpkgs)**, which do the wiring.

## Runtime theming

These tools showed that theme changes can be instant, and that templates
plus reload hooks are enough to reach most apps:

- [matugen](https://github.com/InioX/matugen)
- [wallust](https://codeberg.org/explosion-mental/wallust)
- [pywal](https://github.com/dylanaraps/pywal)

## Reload methods

Plywood's per-app reload choices follow what these desktops already do:

- [Omarchy](https://github.com/basecamp/omarchy)
- [Noctalia](https://github.com/noctalia-dev/noctalia)
- [Caelestia](https://github.com/caelestia-dots/shell)
- [Ryoku](https://github.com/Ryoku-dev/ryoku)

The niri target's color slots follow
[niri-flake](https://github.com/sodiboo/niri-flake)'s Stylix target.

## Tools

The book is built with [mdBook](https://github.com/rust-lang/mdBook).
