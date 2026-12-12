# State file

The pinned state, the preview, and the repo state file share one format.
Plywood is their only writer; other tools change the theme through the CLI
or IPC.

```json
{
  "version": 1,
  "scheme": "gruvbox-dark-hard",
  "name": "Gruvbox dark, hard",
  "author": "Dawid Kurek (...)",
  "system": "base16",
  "polarity": "dark",
  "palette": {
    "base00": "1d2021",
    "base01": "3c3836",
    "...": "...",
    "base0F": "d65d0e"
  },
  "accent": "blue",
  "wallpaper": null,
  "fonts": {
    "monospace": "JetBrainsMono Nerd Font",
    "sansSerif": "Inter"
  }
}
```

| Key         | Meaning                                                                  |
| ----------- | ------------------------------------------------------------------------ |
| `version`   | `1`.                                                                     |
| `scheme`    | Scheme slug.                                                             |
| `name`      | Scheme name.                                                             |
| `author`    | Scheme author.                                                           |
| `system`    | `base16` or `base24`.                                                    |
| `polarity`  | `dark` or `light`.                                                       |
| `palette`   | `base00`..`base0F` (Base24 adds `base10`..`base17`), bare lowercase hex. |
| `accent`    | Accent hue. Missing in older files; the declared accent fills it in.     |
| `wallpaper` | Absolute path or `null`. Not a palette source.                           |
| `fonts`     | Font family per declared role. Omitted when no role is set.              |

Keys are camelCase, and unknown keys are rejected. The palette is a copy,
so a pinned theme does not change when the scheme gallery does. Semantic
colors are derived at render time, not stored.

## Fonts on load

A state's fonts cover exactly the declared roles. Loading a state drops
roles no longer declared, and uses the declared font for new roles and for
fonts that are neither declared nor a candidate any more.

## Unreadable previews

If the preview is unreadable, bare `plywood apply` fails. Other changes
warn and replace it, and `reset` removes it.
