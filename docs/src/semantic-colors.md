# Semantic colors

Templates and Nix configs can name what a color is for instead of a
palette slot. Plywood derives semantic colors from the palette at render
time, so every scheme gets them.

## Roles

| Role                 | Template name          | Default key |
| -------------------- | ---------------------- | ----------- |
| `background`         | `background`           | `base00`    |
| `backgroundAlt`      | `background-alt`       | `base01`    |
| `selection`          | `selection`            | `base02`    |
| `border`             | `border`               | `base03`    |
| `foreground`         | `foreground`           | `base05`    |
| `foregroundAlt`      | `foreground-alt`       | `base04`    |
| `foregroundMuted`    | `foreground-muted`     | `base03`    |
| `foregroundOnAccent` | `foreground-on-accent` | `base00`    |
| `error`              | `error`                | `base08`    |
| `urgent`             | `urgent`               | `base09`    |
| `warning`            | `warning`              | `base0A`    |
| `success`            | `success`              | `base0B`    |
| `info`               | `info`                 | `base0D`    |

## Hues and the accent

| Hue      | Default key | Base24 bright |
| -------- | ----------- | ------------- |
| `red`    | `base08`    | `base12`      |
| `orange` | `base09`    |               |
| `yellow` | `base0A`    | `base13`      |
| `green`  | `base0B`    | `base14`      |
| `cyan`   | `base0C`    | `base15`      |
| `blue`   | `base0D`    | `base16`      |
| `purple` | `base0E`    | `base17`      |
| `brown`  | `base0F`    |               |

`accent` is one of the hues. You declare it, preview others with
`plywood accent set <hue>`, and pin it like a scheme. Scheme and polarity
changes keep it.

## Remaps

Remap a role or hue to another palette key, for every scheme:

```nix
programs.plywood = {
  appearance.accent = "purple";
  semantic.border = "base02";
  semantic.hues.red = "base12";   # Base24 keys fall back on Base16 schemes
};
```

Unknown roles or keys fail at evaluation.

## In templates

Each semantic color has the same variants as a palette key:
`{{accent-hex}}`, `{{background-alt-hex}}`, `{{hue-red-hex}}`,
`{{hue-red-bright-hex}}`, `{{border-rgb-r}}`, and so on. See
[Custom targets and templates](templates.md).

Built-in templates use hues for every accent color and roles where the
app field means that role, so the accent and remaps reach all of them.

## In Nix

`config.lib.plywood.semantic` holds the pinned colors as `#rrggbb`: each
role in camel case, `accent`, and `hues.<hue>`.

```nix
services.mako.settings.border-color = config.lib.plywood.semantic.accent;
```

These change at rebuild, not with previews.
