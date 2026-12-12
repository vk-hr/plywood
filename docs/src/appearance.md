# Fonts, icons, cursor, and opacity

Declare these in `programs.plywood`, not in `stylix.*`. Plywood sets the
matching Stylix options from them, so your own Stylix definitions would
conflict.

## Fonts

Declare a font per role, and list other installed fonts a preview may
pick. Previews can only use installed fonts, so Plywood installs all of
them and turns on `fonts.fontconfig.enable`.

```nix
programs.plywood.fonts = {
  monospace = { name = "JetBrainsMono Nerd Font"; package = pkgs.nerd-fonts.jetbrains-mono; };
  sansSerif = { name = "Inter"; package = pkgs.inter; };
  serif = null;                 # roles left null are not themed
  emoji = { name = "Noto Color Emoji"; package = pkgs.noto-fonts-color-emoji; };
  candidates = [
    { name = "Iosevka"; package = pkgs.iosevka; }
    { name = "IBM Plex Sans"; package = pkgs.ibm-plex; }
  ];
  sizes = { applications = 12; terminal = 12; desktop = 10; popups = 10; };
};
```

```sh
plywood font list
plywood font set monospace Iosevka
```

- Only declared roles are themed. `font set` refuses other roles.
- `emoji` and `sizes` are static: they change at rebuild, not with
  previews.
- A pinned font sets `stylix.fonts.<role>`, so Stylix applies it to every
  target Plywood does not theme on the next rebuild.
- Scheme and polarity changes keep the fonts.

Live font targets: kitty's `font_family`, GTK's `font-name` through dconf,
and the fontconfig `monospace`, `sans-serif`, and `serif` aliases, which
apps read when they start. mpv and Prism Launcher read the fonts at
startup, Blender the sizes, and Qt the pinned fonts at rebuild.

Font names must not have surrounding spaces, single quotes, backslashes,
`&`, `<`, `>`, or control characters.

## Icons

Icon themes follow the polarity:

```nix
programs.plywood.icons = {
  package = pkgs.papirus-icon-theme;
  dark = "Papirus-Dark";
  light = "Papirus";
};
```

GTK apps switch icon themes live with a polarity preview. Qt apps get the
pinned polarity's theme at rebuild. Templates read the theme on screen as
`{{icon-theme}}`.

## Cursor

The cursor is static:

```nix
programs.plywood.cursor = {
  name = "Bibata-Modern-Classic";
  package = pkgs.bibata-cursors;
  size = 24;
};
```

Plywood passes it to `home.pointerCursor` (GTK and X11), the `XCURSOR_*`
variables, Stylix, and the rendered `niri.kdl`.

## Opacity

Opacity is static too, with Stylix's four values:

```nix
programs.plywood.opacity = {
  applications = 1.0;
  desktop = 1.0;
  popups = 0.8;
  terminal = 0.9;
};
```

Plywood sets `stylix.opacity` from it. Below 1.0, kitty gets
`background_opacity` and btop `theme_background = false`, so both work
without Stylix. Other apps read it through Stylix or
`config.programs.plywood.opacity`.
