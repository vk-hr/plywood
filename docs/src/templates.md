# Custom targets and templates

## Custom targets

`targets.custom.<name>` adds a live target from your own template:

```nix
programs.plywood.targets.custom.foot = {
  template = ''
    [colors]
    background={{background-hex}}
    foreground={{foreground-hex}}
    regular1={{hue-red-hex}}
  '';
  output = "foot.ini";
  reload = [ ];
};
```

- `template` is a string or a path to a file.
- `output` is relative to the rendered folder, without `..`.
- `reload` is an argv list, run without a shell and not awaited. `[ ]`
  skips the reload.

Then point the app at `~/.cache/plywood/rendered/foot.ini`, for example
with an `include` line in its Nix-managed config. Names must match
`[A-Za-z0-9][A-Za-z0-9_-]*`, and names and outputs must not collide with
built-in targets.

Pick the reload with the [reload policy](targets.md#reload-policy) in
mind. Match signals by exact process name (`pkill -x`), and check that the
app handles the signal: the default action of `SIGUSR1` and `SIGUSR2` is to
terminate. On NixOS, wrapped programs run as `.<name>-wrapped`, so check
the name with `ps -o comm=`.

## Template syntax

Templates use a subset of Mustache: `{{var}}`, `{{{var}}}` (the same, as
Plywood does not escape), and `{{! comments }}`. Sections fail with an
error, as do unknown variables, so a typo never renders an empty color.

## Variables

Names follow the
[tinted-theming builder spec](https://github.com/tinted-theming/home/blob/main/builder.md),
so most tinted-theming templates work as they are.

### Scheme

| Variable                  | Example              |
| ------------------------- | -------------------- |
| `scheme-name`             | `Gruvbox dark, hard` |
| `scheme-author`           | `Dawid Kurek (...)`  |
| `scheme-slug`             | `gruvbox-dark-hard`  |
| `scheme-system`           | `base16` or `base24` |
| `scheme-variant`          | `dark` or `light`    |
| `scheme-is-light-variant` | `false`              |
| `scheme-is-dark-variant`  | `true`               |
| `color-scheme`            | `prefer-dark`        |

### Colors

Each palette key (`base00`..`base0F`, and `base10`..`base17`) has these
variants. Base16 schemes get the Base24 keys through the spec's fallbacks.

| Variable                    | Example  |
| --------------------------- | -------- |
| `base0D-hex`                | `83a598` |
| `base0D-hex-r` (`-g`, `-b`) | `83`     |
| `base0D-rgb-r` (`-g`, `-b`) | `131`    |
| `base0D-dec-r` (`-g`, `-b`) | `0.5137` |

[Semantic colors](semantic-colors.md) have the same variants:
`background-hex`, `accent-rgb-r`, `hue-red-hex`, `hue-red-bright-hex`, and
so on. Prefer them in new templates: remaps and the accent then apply.
`gnome-accent` holds the nearest GNOME named accent for the accent hue.

### Fonts and icons

| Variable                 | Present when                  |
| ------------------------ | ----------------------------- |
| `font-monospace`         | `fonts.monospace` is declared |
| `font-sans-serif`        | `fonts.sansSerif` is declared |
| `font-serif`             | `fonts.serif` is declared     |
| `font-size-applications` | always                        |
| `font-size-terminal`     | always                        |
| `font-size-desktop`      | always                        |
| `font-size-popups`       | always                        |
| `icon-theme`             | `icons` is declared           |

`icon-theme` is the theme for the polarity on screen.

### Whole state

| Variable     | Holds                                                     |
| ------------ | --------------------------------------------------------- |
| `state-json` | the theme on screen, in the [state file](state.md) format |
| `theme-json` | the same, plus `semantic` colors (bare hex, hues nested)  |

These suit apps and scripts that parse JSON themselves:

```nix
programs.plywood.targets.custom.theme = {
  template = "{{{theme-json}}}";
  output = "theme.json";
};
```

## Templates in a hand-written manifest

Without Home Manager, list targets in the [manifest](manifest.md). A
`name` alone selects a built-in; add `template` for your own.
