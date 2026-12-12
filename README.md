# Plywood

Live theme switching for NixOS and Home Manager.

Declare your theme in Nix, as with [Stylix](https://github.com/nix-community/stylix).
Preview other schemes, polarities, accents, and fonts at runtime, and
running apps follow without a rebuild. When you like a preview, pin it to
your config repo, and the next rebuild makes it part of the generation
(the system or Home Manager build), so rollbacks and reboots bring back
the theme that generation pinned.

```sh
plywood apply catppuccin-mocha   # preview a scheme
plywood polarity toggle          # switch to your light scheme
plywood accent set purple        # change the accent
plywood pin                      # keep it; the next rebuild pins it
plywood reset                    # or go back to the pinned theme
```

**Documentation: <https://vk-hr.github.io/plywood/>**

## Features

- Schemes from the [tinted-theming gallery](https://github.com/tinted-theming/schemes),
  Base16 and Base24, the same ones Stylix uses.
- Previews of scheme, polarity, accent, fonts, and wallpaper path, with no
  rebuild.
- About 30 targets: kitty, btop, Zed, GTK and libadwaita, Qt, niri,
  Nushell, Starship, fzf, bat, Yazi, mpv, OpenCode, and more. Each one
  reloads the best way its app supports.
- Semantic colors (`background`, `border`, `accent`, `error`, ...) with
  remaps that apply to every scheme.
- Custom targets from your own Mustache templates.
- Optional Stylix integration: Plywood feeds Stylix the pinned theme, and
  Stylix keeps theming everything that cannot preview.
- A NixOS module for the console, Limine, fontconfig, and system-level
  Stylix.
- A daemon with a newline-delimited JSON protocol, for bars, launchers,
  and desktop shells.

## Quick start

Plywood needs Nix with flakes and Home Manager. The NixOS module and
Stylix are optional. Add the flake input:

```nix
{
  inputs.plywood = {
    url = "github:vk-hr/plywood";
    inputs.nixpkgs.follows = "nixpkgs";
  };
}
```

Then, in your Home Manager config:

```nix
{ inputs, ... }:
{
  imports = [ inputs.plywood.homeManagerModules.default ];

  programs.plywood = {
    enable = true;
    appearance = {
      polarity = "dark";
      dark = "gruvbox-dark-hard";
      light = "gruvbox-light-hard";
    };
    # A file in a writable checkout of your config. The folder must exist.
    statePath = "/home/me/nixos-config/plywood/theme-state.json";
    # After the first `plywood pin` and `git add`:
    # stateFile = ./plywood/theme-state.json;
  };
}
```

Rebuild, then try `plywood scheme list` and `plywood apply <scheme>`. The
[getting started guide](https://vk-hr.github.io/plywood/getting-started.html)
covers pinning, fonts, the NixOS module, and Stylix.

## How it works

Home Manager wires each app once to a mutable file in
`~/.cache/plywood/rendered/`. On every change, `plywood` renders those
files from the theme on screen and starts each app's reload, without
waiting for it. Previews live in `~/.local/state/plywood/`. `plywood pin`
writes the theme to a JSON file in your config repo, and the generation
reads it from there.

## Credits

Plywood builds on [Stylix](https://github.com/nix-community/stylix) and
[tinted-theming](https://github.com/tinted-theming), and on the runtime
theming ideas of [matugen](https://github.com/InioX/matugen),
[wallust](https://codeberg.org/explosion-mental/wallust), and
[pywal](https://github.com/dylanaraps/pywal). Its reload methods follow
[Omarchy](https://github.com/basecamp/omarchy),
[Noctalia](https://github.com/noctalia-dev/noctalia),
[Caelestia](https://github.com/caelestia-dots/shell), and
[Ryoku](https://github.com/Ryoku-dev/ryoku). See the
[credits](https://vk-hr.github.io/plywood/credits.html) for details.

## Development

```sh
nix develop             # or: direnv allow
cargo test --workspace
nix flake check
```

See [Development](https://vk-hr.github.io/plywood/development.html).

## License

MIT. See [LICENSE](LICENSE).
