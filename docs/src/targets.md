# Built-in targets

A target renders one app's theme into `~/.cache/plywood/rendered/`, wires
the app to read it, and reloads the app when it can. Enable or disable each
one with `programs.plywood.targets.<name>.enable`.

As in Stylix's `autoEnable`, a target follows its program's Home Manager
`enable` where one exists: enabling `programs.kitty` enables the kitty
target. Targets whose files do nothing without the app are on by default.
A few need wiring in your own config and are opt-in.

## Home Manager targets

"When it applies" says when a running app shows a preview.

| Target          | Default                         | When it applies                                        |
| --------------- | ------------------------------- | ------------------------------------------------------ |
| `kitty`         | `programs.kitty.enable`         | Live: kitty (>= 0.47.1) reloads its include            |
| `btop`          | `programs.btop.enable`          | Live: `SIGUSR2` (btop >= 1.3.1)                        |
| `zed`           | `programs.zed-editor.enable`    | Live: Zed watches its themes folder                    |
| `obsidian`      | `programs.obsidian.enable`      | Live through a CSS snippet                             |
| `gtk.colors`    | `true`                          | Polarity and accent live (dconf); CSS at app start     |
| `gtk`           | `fonts.sansSerif != null`       | Live: UI font through dconf                            |
| `gtk.flatpak`   | `gtk.colors.enable`             | At app start                                           |
| `icons`         | `true`                          | Live in GTK with polarity; Qt at rebuild               |
| `qt`            | Home Manager as a NixOS module  | At app start (`qt6ct` palette)                         |
| `niri`          | opt-in                          | Live: niri watches included files                      |
| `nushell`       | `programs.nushell.enable`       | At the next prompt                                     |
| `starship`      | `programs.starship.enable`      | At the next prompt                                     |
| `bat`           | `programs.bat.enable`           | At the next run (rebuilds bat's cache)                 |
| `fzf`           | `programs.fzf.enable`           | At the next run                                        |
| `yazi`          | `programs.yazi.enable`          | At the next start                                      |
| `gitui`         | `programs.gitui.enable`         | At the next start                                      |
| `lazydocker`    | `programs.lazydocker.enable`    | At the next start                                      |
| `opencode`      | `programs.opencode.enable`      | Live: running TUIs rescan themes on `SIGUSR2`          |
| `mpv`           | `programs.mpv.enable`           | At the next start                                      |
| `prismlauncher` | `programs.prismlauncher.enable` | At the next start                                      |
| `spicetify`     | `programs.spicetify.enable`     | At rebuild (spicetify-nix builds Spotify)              |
| `sonora`        | `programs.sonora.enable`        | Live: Sonora watches its themes folder                 |
| `blender`       | `true`                          | At the next start                                      |
| `gtksourceview` | `true`                          | At app start, for apps that select the `plywood` style |
| `xresources`    | `true`                          | Live: `xrdb -merge` when `DISPLAY` is set              |
| `fontconfig`    | `true`                          | At app start                                           |
| `cursor`        | `true`                          | At rebuild (static)                                    |
| `screws`        | `programs.screws.enable`        | Live: `screws ctl theme reload`                        |
| `neovim`        | opt-in                          | Whenever your config reads the file                    |
| `t3code`        | opt-in                          | Live: `t3 theme set plywood`                           |

## Notes per target

**kitty.** Plywood appends `include` lines for the colors and, with
`fonts.monospace`, the font. They come after Stylix's settings, so they
win.

**GTK.** `gtk.css` defines the GTK 3 and 4 and libadwaita colors.
`color-scheme` (which the desktop portal serves to browsers and other
apps) and the libadwaita `accent-color` change live through dconf. GTK 2
gets a matching `gtkrc`.

**Flatpak.** Sandboxed apps cannot read the host's `gtk.css` or follow
links into the store. Activation copies the GTK base theme (`gtk.theme`,
else `adw-gtk3`) to `~/.themes/plywood` and sets global overrides:
`GTK_THEME=plywood` and read-only access to that folder and the rendered
folder. With [nix-flatpak](https://github.com/gmodena/nix-flatpak)
imported, the overrides go through `services.flatpak.overrides`.

**Zed.** Plywood links `~/.config/zed/themes/plywood.json` to the rendered
theme and selects the theme "Plywood". Zed watches its themes folder only
if it existed when Zed started, so restart Zed once after the first switch
that enables the target.

**Obsidian.** Home Manager links `.obsidian/snippets/plywood.css` in each
enabled `programs.obsidian.vaults` entry to the rendered `obsidian.css`.
It enables `plywood` alongside existing snippets in the vault's generated
`appearance.json`. Obsidian
[watches enabled snippets](https://obsidian.md/help/snippets). Plywood
touches the links after a change and applies the preview palette in both
light and dark mode. The base colors follow Stylix’s Obsidian mappings.
Obsidian derives backgrounds, borders, and text from those colors.
Links and controls follow the accent you choose with `plywood accent set`.

This makes Home Manager manage `.obsidian/appearance.json` in those vaults.
If you already have a writable copy, move the settings you want to keep
into the vault's `settings.appearance` and back up the file outside the
vault before switching. Home Manager can then create its link.

For vaults outside Home Manager, set the paths relative to your home
directory. This list replaces the default. An empty list only renders
`obsidian.css`.

```nix
programs.plywood.targets.obsidian = {
  enable = true;
  vaults = [ "Documents/My Notes" "Work" ];
};
```

For paths outside `programs.obsidian.vaults`, Plywood leaves
`appearance.json` alone. In each of those vaults, open **Settings →
Appearance → CSS snippets**, select **Reload snippets**, then enable
**plywood** once.

**niri.** niri has no Home Manager hook, so add the include yourself, at
the end of your niri config (niri 26.04 or later for `optional`):

```kdl
include optional=true "~/.cache/plywood/rendered/niri.kdl"
```

`niri.kdl` sets focus-ring and border colors (`accent` active, `selection`
inactive) and the cursor. `niri-layout.kdl` turns the focus ring off and
the border on; include it before your own layout if you want that, in
place of Stylix's `stylix.kdl`.

**Qt.** The target writes a 21-color `qt6ct` palette, and `qt6ct.conf`
gets the pinned fonts and icon theme. It turns off Stylix's Qt target,
which uses Kvantum.

**Neovim.** The target renders `neovim.json`, the palette keys as
`#rrggbb`. Neovim has no reload signal that is safe to send, so Plywood
does not signal it. Read the file in your config at startup, or watch it
and re-apply your colors.

**T3 Code.** T3 Code ignores symlinks in its themes folder, so the reload
copies the theme to `~/.t3/userdata/themes` and runs
`t3 theme set plywood`. T3 Code has no Home Manager module, so the target
is opt-in. It uses `pkgs.t3code` when your nixpkgs has it, else `t3` from
`PATH`.

**Spotify.** [spicetify-nix](https://github.com/Gerg-L/spicetify-nix)
patches Spotify at build time, so the target sets `programs.spicetify.theme`
to a theme named `plywood` from the pinned palette, with Stylix's color
slots and the red and green hues. Spotify follows a pin after the next
rebuild, not previews. Your own `programs.spicetify.theme` replaces it
entirely.

**Sonora.** Sonora ignores symlinks in its themes folder, so the reload
copies the theme to `~/.config/sonora/themes/plywood.json`. Sonora watches
that folder and applies the change at once. The target follows
`programs.sonora.enable` from Sonora's own Home Manager module and sets
`programs.sonora.settings.appearance.theme = "plywood"` as a default.
Sonora merges those settings into `settings.toml` at every launch, so a
theme picked in the app does not stick; set
`programs.sonora.settings.appearance.theme` to keep another one.

**Screws.** The target renders `screws.json` (the theme on screen with its
semantic colors) and runs `screws ctl theme reload`.

## System targets

The [NixOS module](nixos.md) themes the console and Limine from the pinned
palette, and sets fontconfig defaults and the cursor. These change at
rebuild.

## `palette-json`

A built-in template with no Home Manager option, for hand-written
manifests: it renders the palette as JSON. Most tools are better served by
a [custom target](templates.md) with the `{{state-json}}` or
`{{theme-json}}` variable.

## Reload policy

No single reload method fits every app. Each target uses the first that
works, in this order:

1. Nothing, when the app watches its config or follows the desktop color
   scheme.
2. The app's own reload command or IPC.
3. A signal, only when the app handles it, matched by exact process name.
   The default action of `SIGUSR1` and `SIGUSR2` is to terminate, so a
   wrong match would lose work.
4. A restart, only for stateless daemons. Never terminals or editors.

Plywood never edits your config files in place. Home Manager wires the
includes once.
