//! Persisted theme state.
//!
//! One schema serves three files:
//! - the preview (`previewPath`), written by runtime changes;
//! - the repo state file (`statePath`) in the user's config repo, written by
//!   `plywood pin`, or by every apply with `autoPin`;
//! - the pinned state (`pinnedState`), the generation's read-only copy of
//!   the repo state file.
//!
//! Plywood is the only writer of the first two.

use std::collections::BTreeMap;
use std::io::ErrorKind;
use std::path::Path;

use serde::{Deserialize, Serialize};

use crate::fonts::Fonts;
use crate::scheme::{Polarity, RawScheme, Scheme, System};
use crate::semantic::Hue;
use crate::{Error, Result, check_version, write_atomic};

/// Current `theme-state.json` schema version.
pub const VERSION: u32 = 1;

/// The on-disk theme state.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
pub struct ThemeState {
    pub version: u32,
    /// Scheme slug, as passed to `plywood apply`.
    pub scheme: String,
    /// Human-readable scheme name.
    pub name: String,
    pub author: String,
    pub system: System,
    pub polarity: Polarity,
    /// `base00`..`base0F` (plus `base10`..`base17` for Base24), bare
    /// lowercase hex without `#`.
    pub palette: BTreeMap<String, String>,
    pub wallpaper: Option<String>,
    /// Omitted when no font role is declared, so such states keep the
    /// pre-font file format.
    #[serde(default, skip_serializing_if = "Fonts::is_empty")]
    pub fonts: Fonts,
    /// The hue behind the `accent` role. States written before accents
    /// existed lack it; loading fills in the declared accent.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub accent: Option<Hue>,
}

impl ThemeState {
    pub fn from_scheme(
        scheme: &Scheme,
        wallpaper: Option<String>,
        fonts: Fonts,
        accent: Hue,
    ) -> Self {
        Self {
            version: VERSION,
            scheme: scheme.slug.clone(),
            name: scheme.name.clone(),
            author: scheme.author.clone(),
            system: scheme.system,
            polarity: scheme.polarity,
            palette: scheme
                .palette
                .iter()
                .map(|(key, color)| (key.clone(), color.hex()))
                .collect(),
            wallpaper,
            fonts,
            accent: Some(accent),
        }
    }

    /// Validates the stored palette and returns it as a [`Scheme`].
    pub fn to_scheme(&self, origin: &str) -> Result<Scheme> {
        let raw = RawScheme {
            slug: self.scheme.clone(),
            name: Some(self.name.clone()),
            author: Some(self.author.clone()),
            system: Some(self.system.as_str()),
            variant: Some(self.polarity.as_str()),
            palette: &self.palette,
        };
        Scheme::from_raw(raw, origin)
    }

    /// Loads the state file. Returns `None` when it does not exist yet.
    pub fn load(path: &Path) -> Result<Option<Self>> {
        let json = match std::fs::read_to_string(path) {
            Ok(json) => json,
            Err(err) if err.kind() == ErrorKind::NotFound => return Ok(None),
            Err(source) => {
                return Err(Error::Io {
                    path: path.to_path_buf(),
                    source,
                });
            }
        };
        check_version(&json, path, VERSION)?;
        let state = serde_json::from_str(&json).map_err(|source| Error::Json {
            path: path.to_path_buf(),
            source,
        })?;
        Ok(Some(state))
    }

    /// A wallpaper path stored in the state: absolute, no control characters.
    pub fn check_wallpaper(path: &str) -> Result<()> {
        let bad = |reason| Error::Wallpaper {
            path: path.to_string(),
            reason,
        };
        if path.is_empty() || path.trim() != path || path.chars().any(char::is_control) {
            return Err(bad(
                "must be non-empty, without surrounding spaces or control characters",
            ));
        }
        if !Path::new(path).is_absolute() {
            return Err(bad("must be absolute"));
        }
        Ok(())
    }

    pub fn to_json(&self) -> String {
        let mut json = serde_json::to_string_pretty(self).expect("state serializes");
        json.push('\n');
        json
    }

    /// Writes the state file atomically, creating missing folders.
    pub fn save(&self, path: &Path) -> Result<()> {
        write_atomic(path, self.to_json().as_bytes())
    }

    /// Writes the repo state file. Returns `false` when the file already
    /// holds this state, so the file and its git status stay untouched. The
    /// folder must already exist: creating it would hide a missing or
    /// unmounted checkout.
    pub fn save_to_repo(&self, path: &Path) -> Result<bool> {
        let dir = match path.parent() {
            Some(dir) if !dir.as_os_str().is_empty() => dir,
            _ => Path::new("."),
        };
        if !dir.is_dir() {
            return Err(Error::StateDirMissing {
                dir: dir.to_path_buf(),
            });
        }
        let json = self.to_json();
        if std::fs::read_to_string(path).is_ok_and(|old| old == json) {
            return Ok(false);
        }
        write_atomic(path, json.as_bytes())?;
        Ok(true)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::scheme::tests::GRUVBOX_DARK;
    use crate::testutil::temp_dir;

    #[test]
    fn round_trips_through_disk() {
        let scheme = Scheme::from_yaml("gruvbox", GRUVBOX_DARK, Path::new("g.yaml")).unwrap();
        let state = ThemeState::from_scheme(&scheme, None, Fonts::default(), Hue::Blue);
        let path = temp_dir("state").join("theme-state.json");
        assert_eq!(ThemeState::load(&path).unwrap(), None);
        state.save(&path).unwrap();
        let loaded = ThemeState::load(&path).unwrap().unwrap();
        assert_eq!(loaded, state);
        assert_eq!(loaded.palette["base00"], "1d2021");
        assert_eq!(loaded.to_scheme("theme-state.json").unwrap(), scheme);
        assert!(!state.to_json().contains("fonts"));
        assert!(state.to_json().contains(r#""accent": "blue""#));

        let mut fonts = Fonts::default();
        fonts.set(crate::fonts::Role::Monospace, "Iosevka".into());
        let state = ThemeState::from_scheme(&scheme, None, fonts, Hue::Purple);
        state.save(&path).unwrap();
        assert_eq!(ThemeState::load(&path).unwrap().unwrap(), state);
    }

    #[test]
    fn save_to_repo_needs_folder_and_skips_unchanged() {
        let scheme = Scheme::from_yaml("gruvbox", GRUVBOX_DARK, Path::new("g.yaml")).unwrap();
        let state = ThemeState::from_scheme(&scheme, None, Fonts::default(), Hue::Blue);
        let dir = temp_dir("state-repo");
        let missing = dir.join("not-mounted");
        let err = state
            .save_to_repo(&missing.join("theme-state.json"))
            .unwrap_err();
        assert!(matches!(err, Error::StateDirMissing { .. }), "{err}");
        assert!(!missing.exists());

        let path = dir.join("theme-state.json");
        assert!(state.save_to_repo(&path).unwrap());
        assert!(!state.save_to_repo(&path).unwrap());
    }
}
