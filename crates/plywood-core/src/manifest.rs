//! Target manifest.
//!
//! The Home Manager module (planned) emits `~/.config/plywood/manifest.json`.
//! It declares the state paths, scheme directories, the user's declared
//! appearance, and the enabled targets. Relative paths resolve against the
//! manifest's directory.

use std::collections::HashSet;
use std::path::{Path, PathBuf};

use serde::Deserialize;

use crate::fonts::Fonts;
use crate::scheme::Polarity;
use crate::semantic::{Hue, SemanticConfig};
use crate::target::{self, Target};
use crate::{Error, Result, check_version, io_error, xdg_dir};

/// Current manifest schema version.
pub const VERSION: u32 = 1;

#[derive(Clone, Debug, Deserialize)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
pub struct Manifest {
    pub version: u32,
    /// Repo state file, inside the user's config repo. `plywood pin` writes
    /// it, and the next rebuild pins it.
    pub state_path: PathBuf,
    /// The generation's pinned state: a store copy of the repo state file.
    /// When absent, the declared appearance is pinned.
    #[serde(default)]
    pub pinned_state: Option<PathBuf>,
    /// Runtime preview. Defaults to `$XDG_STATE_HOME/plywood/preview.json`.
    #[serde(default)]
    pub preview_path: Option<PathBuf>,
    /// Also write every applied state to `statePath`, so the next rebuild
    /// pins it without `plywood pin`.
    #[serde(default)]
    pub auto_pin: bool,
    /// Where rendered files go. Defaults to `$XDG_CACHE_HOME/plywood/rendered`.
    #[serde(default)]
    pub rendered_dir: Option<PathBuf>,
    /// Directories searched for `<slug>.yaml` schemes, in order.
    #[serde(default)]
    pub scheme_dirs: Vec<PathBuf>,
    /// The appearance the user declared in Nix. Pinned when the generation
    /// pins no state file.
    pub appearance: Appearance,
    /// Declared fonts and the fonts a preview may pick.
    #[serde(default)]
    pub fonts: FontConfig,
    /// Remaps of semantic roles and hues to palette keys.
    #[serde(default)]
    pub semantic: SemanticConfig,
    /// Icon theme names by polarity. `icon-theme` follows the polarity on
    /// screen.
    #[serde(default)]
    pub icons: Option<IconConfig>,
    #[serde(default)]
    pub targets: Vec<TargetConfig>,
}

/// Icon theme names for each polarity, as in Stylix's `icons`.
#[derive(Clone, Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct IconConfig {
    pub dark: String,
    pub light: String,
}

impl IconConfig {
    pub fn for_polarity(&self, polarity: Polarity) -> &str {
        match polarity {
            Polarity::Dark => &self.dark,
            Polarity::Light => &self.light,
        }
    }
}

/// Declared fonts, pinned when the pinned state sets none, and the
/// installed fonts a preview may pick.
#[derive(Clone, Debug, Default, Deserialize)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
pub struct FontConfig {
    #[serde(default)]
    pub monospace: Option<String>,
    #[serde(default)]
    pub sans_serif: Option<String>,
    #[serde(default)]
    pub serif: Option<String>,
    /// More installed fonts. Declared fonts are candidates too.
    #[serde(default)]
    pub candidates: Vec<String>,
    #[serde(default)]
    pub sizes: FontSizes,
}

/// Font sizes in points, as in Stylix. Previews do not change them.
#[derive(Clone, Debug, Default, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct FontSizes {
    /// Application UI, such as GTK's font size.
    #[serde(default)]
    pub applications: Option<f64>,
    /// Terminals and text editors.
    #[serde(default)]
    pub terminal: Option<f64>,
    /// Window titles, bars, and other desktop elements.
    #[serde(default)]
    pub desktop: Option<f64>,
    /// Notifications, popups, and other overlays.
    #[serde(default)]
    pub popups: Option<f64>,
}

impl FontSizes {
    /// `(name, size)` for each set size.
    pub fn iter(&self) -> impl Iterator<Item = (&'static str, f64)> {
        [
            ("applications", self.applications),
            ("terminal", self.terminal),
            ("desktop", self.desktop),
            ("popups", self.popups),
        ]
        .into_iter()
        .filter_map(|(name, size)| Some((name, size?)))
    }
}

impl FontConfig {
    pub fn declared(&self) -> Fonts {
        Fonts {
            monospace: self.monospace.clone(),
            sans_serif: self.sans_serif.clone(),
            serif: self.serif.clone(),
        }
    }

    /// Declared fonts first, then candidates, without duplicates.
    pub fn choices(&self) -> Vec<&str> {
        let mut names: Vec<&str> = Vec::new();
        let declared = [&self.monospace, &self.sans_serif, &self.serif];
        let all = declared.into_iter().flatten().chain(&self.candidates);
        for name in all {
            if !names.contains(&name.as_str()) {
                names.push(name);
            }
        }
        names
    }
}

/// Declared appearance: the starting polarity, the scheme for each one, and
/// the accent hue.
#[derive(Clone, Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Appearance {
    pub polarity: Polarity,
    /// Pinned when the pinned state names no accent.
    #[serde(default)]
    pub accent: Hue,
    /// Wallpaper path pinned with the declared appearance.
    #[serde(default)]
    pub wallpaper: Option<String>,
    #[serde(default)]
    pub dark: Option<String>,
    #[serde(default)]
    pub light: Option<String>,
}

impl Appearance {
    pub fn scheme_for(&self, polarity: Polarity) -> Result<&str> {
        match polarity {
            Polarity::Dark => self.dark.as_deref(),
            Polarity::Light => self.light.as_deref(),
        }
        .ok_or(Error::MissingAppearance(polarity))
    }
}

/// One enabled target. `name` selects a built-in target unless `template`
/// is set.
#[derive(Clone, Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct TargetConfig {
    pub name: String,
    /// Custom template file. Overrides the built-in template.
    #[serde(default)]
    pub template: Option<PathBuf>,
    /// Output file, relative to the rendered dir.
    #[serde(default)]
    pub output: Option<PathBuf>,
    /// Reload argv. Omit for the built-in default; `[]` disables reload.
    #[serde(default)]
    pub reload: Option<Vec<String>>,
}

impl Manifest {
    /// `$XDG_CONFIG_HOME/plywood/manifest.json`.
    pub fn default_path() -> Option<PathBuf> {
        xdg_dir("XDG_CONFIG_HOME", ".config").map(|dir| dir.join("plywood/manifest.json"))
    }

    pub fn load(path: &Path) -> Result<Self> {
        let json = std::fs::read_to_string(path).map_err(io_error(path))?;
        check_version(&json, path, VERSION)?;
        let mut manifest: Self = serde_json::from_str(&json).map_err(|source| Error::Json {
            path: path.to_path_buf(),
            source,
        })?;
        let invalid = |reason: String| Error::InvalidManifest {
            path: path.to_path_buf(),
            reason,
        };
        manifest
            .appearance
            .scheme_for(manifest.appearance.polarity)
            .map_err(|err| invalid(err.to_string()))?;

        let base = path.parent().unwrap_or(Path::new("."));
        let resolve = |p: &mut PathBuf| {
            if p.is_relative() {
                *p = base.join(&*p);
            }
        };
        resolve(&mut manifest.state_path);
        for path in [
            &mut manifest.pinned_state,
            &mut manifest.preview_path,
            &mut manifest.rendered_dir,
        ]
        .into_iter()
        .flatten()
        {
            resolve(path);
        }
        manifest.scheme_dirs.iter_mut().for_each(resolve);
        let appearance = &mut manifest.appearance;
        for scheme in [&mut appearance.dark, &mut appearance.light]
            .into_iter()
            .flatten()
        {
            if scheme.contains('/') && Path::new(scheme.as_str()).is_relative() {
                *scheme = base.join(&*scheme).to_string_lossy().into_owned();
            }
        }
        for target in &mut manifest.targets {
            if let Some(template) = &mut target.template {
                resolve(template);
            }
        }

        manifest.semantic.validate().map_err(invalid)?;
        if let Some(path) = &manifest.appearance.wallpaper {
            crate::state::ThemeState::check_wallpaper(path)
                .map_err(|err| invalid(err.to_string()))?;
        }

        // Font names end up in a quoted dconf value (`gtk-font`) and in
        // fontconfig XML (`fontconfig`).
        for name in manifest.fonts.choices() {
            let unsafe_char = |c: char| "'\\&<>".contains(c) || c.is_control();
            if name.is_empty() || name.trim() != name || name.contains(unsafe_char) {
                return Err(invalid(format!(
                    "font name `{name}` must be non-empty, without surrounding spaces, single quotes, backslashes, `&`, `<`, `>`, or control characters"
                )));
            }
        }

        // Icon theme names end up in a quoted dconf value (`gtk-icons`).
        if let Some(icons) = &manifest.icons {
            for name in [&icons.dark, &icons.light] {
                let unsafe_char = |c: char| c == '\'' || c == '\\' || c.is_control();
                if name.is_empty() || name.trim() != name || name.contains(unsafe_char) {
                    return Err(invalid(format!(
                        "icon theme `{name}` must be non-empty, without surrounding spaces, single quotes, backslashes, or control characters"
                    )));
                }
            }
        }

        // Catch config errors here, so a bad target never surfaces mid-apply.
        let targets = manifest.targets().map_err(|err| invalid(err.to_string()))?;
        let (mut names, mut outputs) = (HashSet::new(), HashSet::new());
        for target in &targets {
            if !names.insert(&target.name) || !outputs.insert(&target.output) {
                return Err(invalid(format!(
                    "target `{}`: duplicate name or output",
                    target.name
                )));
            }
        }
        Ok(manifest)
    }

    pub fn preview_path(&self) -> PathBuf {
        self.preview_path
            .clone()
            .or_else(|| {
                xdg_dir("XDG_STATE_HOME", ".local/state").map(|d| d.join("plywood/preview.json"))
            })
            .unwrap_or_else(|| PathBuf::from("plywood-preview.json"))
    }

    pub fn rendered_dir(&self) -> PathBuf {
        self.rendered_dir
            .clone()
            .or_else(|| xdg_dir("XDG_CACHE_HOME", ".cache").map(|d| d.join("plywood/rendered")))
            .unwrap_or_else(|| PathBuf::from("plywood-rendered"))
    }

    /// Resolves targets against the built-ins. Fails on unknown names.
    pub fn targets(&self) -> Result<Vec<Target>> {
        let dir = self.rendered_dir();
        self.targets
            .iter()
            .map(|config| target::resolve(config, &dir))
            .collect()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::testutil::temp_dir;

    #[test]
    fn resolves_relative_paths_and_rejects_escaping_output() {
        let dir = temp_dir("manifest");
        let path = dir.join("manifest.json");
        std::fs::write(
            &path,
            r#"{
              "version": 1,
              "statePath": "state/theme-state.json",
              "pinnedState": "pinned.json",
              "previewPath": "preview/preview.json",
              "renderedDir": "rendered",
              "schemeDirs": ["schemes"],
              "appearance": { "polarity": "dark", "dark": "gruvbox-dark-hard" },
              "targets": [{ "name": "kitty" }]
            }"#,
        )
        .unwrap();
        let manifest = Manifest::load(&path).unwrap();
        assert_eq!(manifest.state_path, dir.join("state/theme-state.json"));
        assert_eq!(manifest.pinned_state, Some(dir.join("pinned.json")));
        assert_eq!(manifest.preview_path(), dir.join("preview/preview.json"));
        assert!(!manifest.auto_pin);
        assert_eq!(manifest.scheme_dirs, [dir.join("schemes")]);
        assert_eq!(
            manifest.targets().unwrap()[0].output,
            dir.join("rendered/kitty.conf")
        );

        let json = std::fs::read_to_string(&path).unwrap().replace(
            r#"{ "name": "kitty" }"#,
            r#"{ "name": "kitty", "output": "../x" }"#,
        );
        std::fs::write(&path, json).unwrap();
        assert!(Manifest::load(&path).is_err());
    }

    #[test]
    fn requires_scheme_for_declared_polarity() {
        let dir = temp_dir("manifest-appearance");
        let path = dir.join("manifest.json");
        std::fs::write(
            &path,
            r#"{ "version": 1, "statePath": "s.json",
                 "appearance": { "polarity": "light", "dark": "x" } }"#,
        )
        .unwrap();
        let err = Manifest::load(&path).unwrap_err().to_string();
        assert!(err.contains("no light scheme"), "{err}");
    }

    #[test]
    fn rejects_bad_targets_at_load() {
        let dir = temp_dir("manifest-targets");
        let path = dir.join("manifest.json");
        let load = |targets: &str| {
            std::fs::write(
                &path,
                format!(
                    r#"{{ "version": 1, "statePath": "s.json", "renderedDir": "r",
                          "appearance": {{ "polarity": "dark", "dark": "x" }},
                          "targets": {targets} }}"#
                ),
            )
            .unwrap();
            Manifest::load(&path).map_err(|err| err.to_string())
        };
        assert!(
            load(r#"[{ "name": "nope" }]"#)
                .unwrap_err()
                .contains("unknown")
        );
        let escaping = r#"[{ "name": "../../x", "template": "t.mustache" }]"#;
        assert!(load(escaping).unwrap_err().contains("relative path"));
        assert!(load(r#"[{ "name": "kitty", "output": "" }]"#).is_err());
        let dup = r#"[{ "name": "kitty" }, { "name": "kitty" }]"#;
        assert!(load(dup).unwrap_err().contains("duplicate"));
        // A custom target whose output defaults to its own name is fine.
        assert!(load(r#"[{ "name": "custom", "template": "t.mustache" }]"#).is_ok());
    }

    #[test]
    fn lists_font_choices_and_rejects_unsafe_names() {
        let dir = temp_dir("manifest-fonts");
        let path = dir.join("manifest.json");
        let load = |fonts: &str| {
            std::fs::write(
                &path,
                format!(
                    r#"{{ "version": 1, "statePath": "s.json",
                          "appearance": {{ "polarity": "dark", "dark": "x" }},
                          "fonts": {fonts} }}"#
                ),
            )
            .unwrap();
            Manifest::load(&path).map_err(|err| err.to_string())
        };
        let manifest = load(
            r#"{ "monospace": "Mono A", "sansSerif": "Sans A",
                 "candidates": ["Mono B", "Mono A"],
                 "sizes": { "applications": 11, "terminal": 12.5, "popups": 10 } }"#,
        )
        .unwrap();
        assert_eq!(manifest.fonts.choices(), ["Mono A", "Sans A", "Mono B"]);
        assert_eq!(manifest.fonts.declared().serif, None);
        let sizes: Vec<_> = manifest.fonts.sizes.iter().collect();
        assert_eq!(
            sizes,
            [("applications", 11.0), ("terminal", 12.5), ("popups", 10.0)]
        );
        assert!(
            load(r#"{ "candidates": ["It's"] }"#)
                .unwrap_err()
                .contains("single quotes")
        );
        for name in ["A & B", "A <B>"] {
            let fonts = format!(r#"{{ "sansSerif": "{name}" }}"#);
            assert!(load(&fonts).is_err(), "{name}");
        }
        assert!(load(r#"{ "monospace": " " }"#).is_err());
        assert!(load(r#"{ "monospace": "Inter " }"#).is_err());
    }

    #[test]
    fn reads_accent_and_rejects_bad_semantic_remaps() {
        let dir = temp_dir("manifest-semantic");
        let path = dir.join("manifest.json");
        let load = |appearance: &str, semantic: &str| {
            std::fs::write(
                &path,
                format!(
                    r#"{{ "version": 1, "statePath": "s.json",
                          "appearance": {{ "polarity": "dark", "dark": "x" {appearance} }},
                          "semantic": {semantic} }}"#
                ),
            )
            .unwrap();
            Manifest::load(&path).map_err(|err| err.to_string())
        };
        let manifest = load("", r#"{ "roles": { "border": "base0a" } }"#).unwrap();
        assert_eq!(manifest.appearance.accent, Hue::Blue);
        assert_eq!(manifest.semantic.roles["border"], "base0A");
        let manifest = load(r#", "accent": "green""#, "{}").unwrap();
        assert_eq!(manifest.appearance.accent, Hue::Green);
        assert!(load(r#", "accent": "pink""#, "{}").is_err());
        let err = load("", r#"{ "roles": { "accent": "base08" } }"#).unwrap_err();
        assert!(err.contains("unknown semantic role `accent`"), "{err}");
        assert!(load("", r#"{ "hues": { "red": "base24" } }"#).is_err());
    }

    #[test]
    fn reads_and_checks_icon_themes() {
        let dir = temp_dir("manifest-icons");
        let path = dir.join("manifest.json");
        let load = |icons: &str| {
            std::fs::write(
                &path,
                format!(
                    r#"{{ "version": 1, "statePath": "s.json",
                          "appearance": {{ "polarity": "dark", "dark": "x" }},
                          "icons": {icons} }}"#
                ),
            )
            .unwrap();
            Manifest::load(&path).map_err(|err| err.to_string())
        };
        let manifest = load(r#"{ "dark": "Papirus-Dark", "light": "Papirus" }"#).unwrap();
        let icons = manifest.icons.unwrap();
        assert_eq!(icons.for_polarity(Polarity::Dark), "Papirus-Dark");
        assert_eq!(icons.for_polarity(Polarity::Light), "Papirus");
        let err = load(r#"{ "dark": "It's", "light": "Papirus" }"#).unwrap_err();
        assert!(err.contains("icon theme"), "{err}");
        assert!(load(r#"{ "dark": "Papirus-Dark" }"#).is_err());
    }

    #[test]
    fn reports_newer_version_before_unknown_fields() {
        let dir = temp_dir("manifest-version");
        let path = dir.join("manifest.json");
        std::fs::write(&path, r#"{ "version": 2, "futureField": true }"#).unwrap();
        let err = Manifest::load(&path).unwrap_err().to_string();
        assert!(err.contains("unsupported version 2"), "{err}");
    }
}
