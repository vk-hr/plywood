//! Built-in targets and target resolution.
//!
//! The built-ins are a small test set. The full initial scope is in
//! `AGENTS.md`.

use std::path::{Component, Path, PathBuf};

use crate::manifest::TargetConfig;
use crate::{Error, Result, io_error};

/// A built-in target: template, output file name, and default reload argv.
/// The default reload arguments are templates too, with the same variables.
#[derive(Debug)]
pub struct Builtin {
    pub name: &'static str,
    pub output: &'static str,
    pub template: &'static str,
    pub reload: &'static [&'static str],
}

pub const BUILTINS: &[Builtin] = &[
    Builtin {
        name: "kitty",
        output: "kitty.conf",
        template: include_str!("../../../targets/kitty/kitty.conf.mustache"),
        // kitty >= 0.47.1 reloads its config and included files when they
        // change (`auto_reload_config`). A signal would also miss on NixOS,
        // where the process is named `.kitty-wrapped`.
        reload: &[],
    },
    Builtin {
        name: "kitty-font",
        output: "kitty-font.conf",
        template: include_str!("../../../targets/kitty/kitty-font.conf.mustache"),
        reload: &[],
    },
    Builtin {
        name: "btop",
        output: "btop.theme",
        template: include_str!("../../../targets/btop/btop.theme.mustache"),
        // btop >= 1.3.1 reloads config and theme on SIGUSR2.
        reload: &["pkill", "-USR2", "-x", "btop"],
    },
    Builtin {
        name: "gtk",
        output: "gtk.css",
        template: include_str!("../../../targets/gtk/gtk.css.mustache"),
        // GTK 3 and GTK 4 read `gtk.css` at startup. GTK 4.22 can be forced
        // to re-read it by pulsing an a11y setting; that flickers the
        // setting, so Plywood does not. Polarity and the named accent are
        // the `gtk-scheme` and `gtk-accent` targets.
        reload: &[],
    },
    Builtin {
        name: "gtk-scheme",
        output: "gtk-scheme.txt",
        template: include_str!("../../../targets/gtk/gtk-scheme.txt.mustache"),
        // xdg-desktop-portal-gtk reads this key and serves it as
        // `org.freedesktop.appearance` `color-scheme`. `dconf` talks to
        // dconf-service; `gsettings` can write to memory and change nothing.
        reload: &[
            "dconf",
            "write",
            "/org/gnome/desktop/interface/color-scheme",
            "'{{color-scheme}}'",
        ],
    },
    Builtin {
        name: "gtk-accent",
        output: "gtk-accent.txt",
        template: include_str!("../../../targets/gtk/gtk-accent.txt.mustache"),
        // libadwaita snaps this to a named accent and updates live.
        reload: &[
            "dconf",
            "write",
            "/org/gnome/desktop/interface/accent-color",
            "'{{gnome-accent}}'",
        ],
    },
    Builtin {
        name: "qt",
        output: "qt6ct-colors.conf",
        template: include_str!("../../../targets/qt/qt6ct.conf.mustache"),
        // qt6ct reads the palette when an app starts. It watches its config
        // directory for files appearing, not the contents of a scheme file,
        // so a running app keeps the palette it started with.
        reload: &[],
    },
    Builtin {
        name: "gtk-font",
        output: "gtk-font.txt",
        // The output records the value written to dconf, so an unchanged
        // font skips the write.
        template: include_str!("../../../targets/gtk/gtk-font.txt.mustache"),
        // GTK reads `font-name` through dconf, as Home Manager's `gtk.font`
        // sets it. `dconf` talks to dconf-service directly; `gsettings`
        // silently writes to memory without the dconf GIO module.
        reload: &[
            "dconf",
            "write",
            "/org/gnome/desktop/interface/font-name",
            "'{{font-sans-serif}} {{font-size-applications}}'",
        ],
    },
    Builtin {
        name: "gtk-icons",
        output: "gtk-icons.txt",
        // Records the value written to dconf, as `gtk-font` does.
        template: include_str!("../../../targets/icons/gtk-icons.txt.mustache"),
        // GTK reads `icon-theme` through dconf (and the settings portal),
        // as Home Manager's `gtk.iconTheme` sets it, and swaps icons live.
        reload: &[
            "dconf",
            "write",
            "/org/gnome/desktop/interface/icon-theme",
            "'{{icon-theme}}'",
        ],
    },
    Builtin {
        name: "niri",
        output: "niri.kdl",
        template: include_str!("../../../targets/niri/niri.kdl.mustache"),
        // niri >= 25.11 watches included files and reloads on change.
        reload: &[],
    },
    Builtin {
        name: "niri-layout",
        output: "niri-layout.kdl",
        // Include before the main config, in place of Stylix's stylix.kdl.
        // The color include stays last so it can override these defaults.
        template: include_str!("../../../targets/niri/niri-layout.kdl.mustache"),
        reload: &[],
    },
    Builtin {
        name: "zed",
        output: "zed.json",
        template: include_str!("../../../targets/zed/zed.json.mustache"),
        // Zed reloads a theme when its entry in `~/.config/zed/themes`
        // changes. Plywood's file lives elsewhere, so the Home Manager
        // module sets a reload that touches that entry.
        reload: &[],
    },
    Builtin {
        name: "bat",
        output: "bat.tmTheme",
        template: include_str!("../../../targets/bat/bat.tmTheme.mustache"),
        // bat reads themes from a cache that `bat cache --build` fills from
        // its themes folder, where the Home Manager module links this file.
        reload: &["bat", "cache", "--build"],
    },
    Builtin {
        name: "fzf",
        output: "fzf.opts",
        // `FZF_DEFAULT_OPTS_FILE` points here, so each fzf run reads it.
        template: include_str!("../../../targets/fzf/fzf.opts.mustache"),
        reload: &[],
    },
    Builtin {
        name: "nushell",
        output: "nushell.json",
        // Nushell's `color_config`, which a `pre_prompt` hook loads, so the
        // next prompt in every shell picks it up.
        template: include_str!("../../../targets/nushell/nushell.json.mustache"),
        reload: &[],
    },
    Builtin {
        name: "gitui",
        output: "gitui.ron",
        // gitui reads its theme at startup.
        template: include_str!("../../../targets/gitui/gitui.ron.mustache"),
        reload: &[],
    },
    Builtin {
        name: "opencode",
        output: "opencode.json",
        // An OpenCode 2 theme. Its TUI rescans custom themes on SIGUSR2. The
        // background server has no handler and would die, so only processes
        // that handle the signal get it. On NixOS the process may be named
        // `.opencode-wrapped` (truncated) or `opencode.exe`.
        template: include_str!("../../../targets/opencode/opencode.json.mustache"),
        reload: &[
            "pkill",
            "-USR2",
            "--require-handler",
            "-x",
            "\\.?opencode.*",
        ],
    },
    Builtin {
        name: "t3code",
        output: "t3.json",
        template: include_str!("../../../targets/t3code/t3.json.mustache"),
        // The Home Manager module copies this into T3 Code's themes folder
        // and runs `t3 theme set`. A symlink is ignored.
        reload: &[],
    },
    Builtin {
        name: "neovim",
        output: "neovim.json",
        template: include_str!("../../../targets/neovim/neovim.json.mustache"),
        // Neovim has no theme-reload signal. Signaling it would terminate
        // the process. The config reads this file.
        reload: &[],
    },
    Builtin {
        name: "xresources",
        output: "xresources",
        template: include_str!("../../../targets/xresources/xresources.mustache"),
        // The module merges the rendered file; the path is not known here.
        reload: &[],
    },
    Builtin {
        name: "gtk2",
        output: "gtk2.rc",
        template: include_str!("../../../targets/gtk/gtk2.rc.mustache"),
        // GTK 2 reads gtkrc at startup.
        reload: &[],
    },
    Builtin {
        name: "mpv",
        output: "mpv.conf",
        template: include_str!("../../../targets/mpv/mpv.conf.mustache"),
        // mpv reads its config at startup.
        reload: &[],
    },
    Builtin {
        name: "gtksourceview",
        output: "gtksourceview.xml",
        template: include_str!("../../../targets/gtksourceview/style.xml.mustache"),
        // GtkSourceView reads styles at startup.
        reload: &[],
    },
    Builtin {
        name: "spicetify",
        output: "spicetify.ini",
        template: include_str!("../../../targets/spicetify/color.ini.mustache"),
        // The module copies this into Spicetify's themes folder and runs
        // `spicetify apply`, which restarts Spotify.
        reload: &[],
    },
    Builtin {
        name: "prismlauncher",
        output: "prismlauncher.json",
        template: include_str!("../../../targets/prismlauncher/theme.json.mustache"),
        // Prism Launcher reads themes at startup.
        reload: &[],
    },
    Builtin {
        name: "chromium",
        output: "chromium/manifest.json",
        template: include_str!("../../../targets/chromium/manifest.json.mustache"),
        // Chromium reads a theme extension at startup.
        reload: &[],
    },
    Builtin {
        name: "blender",
        output: "blender.xml",
        template: include_str!("../../../targets/blender/blender.xml.mustache"),
        // Blender reads the theme at startup. The module's startup script
        // selects it.
        reload: &[],
    },
    Builtin {
        name: "screws",
        output: "screws.json",
        // The theme on screen in Plywood's state schema, plus the resolved
        // `semantic` colors.
        template: include_str!("../../../targets/screws/screws.json.mustache"),
        reload: &["screws", "ctl", "theme", "reload"],
    },
    Builtin {
        name: "palette-json",
        output: "palette.json",
        template: include_str!("../../../targets/palette-json/palette.json.mustache"),
        reload: &[],
    },
];

pub fn builtin(name: &str) -> Option<&'static Builtin> {
    BUILTINS.iter().find(|builtin| builtin.name == name)
}

/// A target ready to render.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Target {
    pub name: String,
    pub template: TemplateSource,
    pub output: PathBuf,
    pub reload: Vec<String>,
    /// The reload argv is a built-in default whose arguments are templates.
    /// A `reload` from the manifest is used as is.
    pub reload_is_template: bool,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum TemplateSource {
    Builtin(&'static str),
    File(PathBuf),
}

impl TemplateSource {
    pub fn read(&self) -> Result<String> {
        match self {
            Self::Builtin(template) => Ok((*template).to_string()),
            Self::File(path) => std::fs::read_to_string(path).map_err(io_error(path)),
        }
    }
}

pub(crate) fn resolve(config: &TargetConfig, rendered_dir: &Path) -> Result<Target> {
    let builtin = builtin(&config.name);
    let template = match (&config.template, builtin) {
        (Some(path), _) => TemplateSource::File(path.clone()),
        (None, Some(builtin)) => TemplateSource::Builtin(builtin.template),
        (None, None) => return Err(Error::UnknownTarget(config.name.clone())),
    };
    let output = config
        .output
        .clone()
        .or_else(|| builtin.map(|b| PathBuf::from(b.output)))
        .unwrap_or_else(|| PathBuf::from(&config.name));
    let reload_is_template = config.reload.is_none() && builtin.is_some();
    let reload = config.reload.clone().unwrap_or_else(|| {
        builtin
            .map(|b| b.reload.iter().map(|s| s.to_string()).collect())
            .unwrap_or_default()
    });
    let plain = output.components().next().is_some()
        && output
            .components()
            .all(|c| matches!(c, Component::Normal(_)));
    if !plain {
        return Err(Error::Target {
            target: config.name.clone(),
            reason: format!(
                "output `{}` must be a non-empty relative path without `..`",
                output.display()
            ),
        });
    }
    Ok(Target {
        name: config.name.clone(),
        template,
        output: rendered_dir.join(output),
        reload,
        reload_is_template,
    })
}
