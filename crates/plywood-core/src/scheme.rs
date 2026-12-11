//! Scheme and palette model.
//!
//! Loads Base16/Base24 schemes in the `tinted-theming/schemes` YAML format,
//! the same gallery Stylix uses. Accent and signal overrides, wallpaper
//! palettes, and font metadata come later.

use std::collections::BTreeMap;
use std::fmt;
use std::path::{Path, PathBuf};

use serde::{Deserialize, Serialize};

use crate::{Error, Result, io_error};

/// Light or dark appearance. Matches the tinted-theming `variant` field and
/// Stylix's `polarity` option.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Polarity {
    Dark,
    Light,
}

impl Polarity {
    pub fn toggle(self) -> Self {
        match self {
            Self::Dark => Self::Light,
            Self::Light => Self::Dark,
        }
    }

    pub fn as_str(self) -> &'static str {
        match self {
            Self::Dark => "dark",
            Self::Light => "light",
        }
    }
}

impl fmt::Display for Polarity {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(self.as_str())
    }
}

/// Scheme system: Base16 (`base00`..`base0F`) or Base24 (adds `base10`..`base17`).
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum System {
    Base16,
    Base24,
}

impl System {
    /// Canonical palette keys for this system, such as `base0A`.
    pub fn keys(self) -> impl Iterator<Item = String> {
        let count = match self {
            Self::Base16 => 16,
            Self::Base24 => 24,
        };
        (0..count).map(|i| format!("base{i:02X}"))
    }

    pub fn as_str(self) -> &'static str {
        match self {
            Self::Base16 => "base16",
            Self::Base24 => "base24",
        }
    }
}

/// An sRGB color with 8-bit channels.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Rgb(pub [u8; 3]);

impl Rgb {
    /// Parses `RRGGBB` or `#RRGGBB`.
    pub fn from_hex(hex: &str) -> Option<Self> {
        let hex = hex.strip_prefix('#').unwrap_or(hex);
        if hex.len() != 6 || !hex.bytes().all(|b| b.is_ascii_hexdigit()) {
            return None;
        }
        let channel = |i: usize| u8::from_str_radix(&hex[i..i + 2], 16).ok();
        Some(Self([channel(0)?, channel(2)?, channel(4)?]))
    }

    /// Opaque blend: `percent` parts of `self` over `100 - percent` of `bg`.
    pub fn mix(self, bg: Self, percent: u8) -> Self {
        let percent = u16::from(percent.min(100));
        let channel = |fg: u8, bg: u8| {
            ((u16::from(fg) * percent + u16::from(bg) * (100 - percent)) / 100) as u8
        };
        Self([
            channel(self.0[0], bg.0[0]),
            channel(self.0[1], bg.0[1]),
            channel(self.0[2], bg.0[2]),
        ])
    }

    /// Lowercase `rrggbb` without `#`.
    pub fn hex(self) -> String {
        let [r, g, b] = self.0;
        format!("{r:02x}{g:02x}{b:02x}")
    }

    fn luminance(self) -> f64 {
        let [r, g, b] = self.0.map(|c| f64::from(c) / 255.0);
        0.2126 * r + 0.7152 * g + 0.0722 * b
    }
}

/// A resolved scheme: metadata plus a complete palette.
#[derive(Clone, Debug, PartialEq)]
pub struct Scheme {
    /// Identifier used by `plywood apply`, usually the file stem.
    pub slug: String,
    pub name: String,
    pub author: String,
    pub system: System,
    pub polarity: Polarity,
    /// Keys are canonical (`base00`..`base0F`, plus `base10`..`base17`).
    pub palette: BTreeMap<String, Rgb>,
}

/// Raw scheme data before validation. Shared by YAML scheme files and the
/// state file.
pub(crate) struct RawScheme<'a> {
    pub slug: String,
    pub name: Option<String>,
    pub author: Option<String>,
    pub system: Option<&'a str>,
    pub variant: Option<&'a str>,
    pub palette: &'a BTreeMap<String, String>,
}

impl Scheme {
    pub(crate) fn from_raw(raw: RawScheme<'_>, origin: &str) -> Result<Self> {
        let invalid = |reason: String| Error::InvalidScheme {
            origin: origin.to_string(),
            reason,
        };
        let system = match raw.system.unwrap_or("base16") {
            "base16" => System::Base16,
            "base24" => System::Base24,
            other => return Err(invalid(format!("unsupported system `{other}`"))),
        };
        let mut given = BTreeMap::new();
        for (key, value) in raw.palette {
            let key = canonical_key(key).ok_or_else(|| invalid(format!("unknown key `{key}`")))?;
            let color = Rgb::from_hex(value)
                .ok_or_else(|| invalid(format!("`{key}` is not a hex color: `{value}`")))?;
            given.insert(key, color);
        }
        let mut palette = BTreeMap::new();
        for key in system.keys() {
            let color = given
                .remove(&key)
                .ok_or_else(|| invalid(format!("missing `{key}`")))?;
            palette.insert(key, color);
        }
        if let Some(extra) = given.keys().next() {
            return Err(invalid(format!(
                "`{extra}` is not part of {}",
                system.as_str()
            )));
        }
        let polarity = match raw.variant {
            Some("dark") => Polarity::Dark,
            Some("light") => Polarity::Light,
            Some(other) => return Err(invalid(format!("unknown variant `{other}`"))),
            None if palette["base00"].luminance() < 0.5 => Polarity::Dark,
            None => Polarity::Light,
        };
        Ok(Self {
            name: raw.name.unwrap_or_else(|| raw.slug.clone()),
            slug: raw.slug,
            author: raw.author.unwrap_or_default(),
            system,
            polarity,
            palette,
        })
    }

    /// A palette color. Base24 keys a Base16 scheme lacks fall back as the
    /// tinted-theming spec maps them (`base12` to `base08`, and so on).
    pub fn color(&self, key: &str) -> Option<Rgb> {
        let fallback = match key {
            "base10" | "base11" => "base00",
            "base12" => "base08",
            "base13" => "base0A",
            "base14" => "base0B",
            "base15" => "base0C",
            "base16" => "base0D",
            "base17" => "base0E",
            other => other,
        };
        self.palette
            .get(key)
            .or_else(|| self.palette.get(fallback))
            .copied()
    }

    /// Parses a tinted-theming YAML scheme. `slug` names the scheme.
    pub fn from_yaml(slug: &str, yaml: &str, path: &Path) -> Result<Self> {
        #[derive(Deserialize)]
        struct File {
            system: Option<String>,
            name: Option<String>,
            author: Option<String>,
            variant: Option<String>,
            palette: BTreeMap<String, String>,
        }
        let file: File = serde_saphyr::from_str(yaml).map_err(|err| Error::Yaml {
            path: path.to_path_buf(),
            message: err.to_string(),
        })?;
        let raw = RawScheme {
            slug: slug.to_string(),
            name: file.name,
            author: file.author,
            system: file.system.as_deref(),
            variant: file.variant.as_deref(),
            palette: &file.palette,
        };
        Self::from_raw(raw, &path.display().to_string())
    }

    /// Loads a scheme file. The slug is the file stem.
    pub fn load(path: &Path) -> Result<Self> {
        let yaml = std::fs::read_to_string(path).map_err(io_error(path))?;
        let slug = path
            .file_stem()
            .map_or_else(String::new, |stem| stem.to_string_lossy().into_owned());
        Self::from_yaml(&slug, &yaml, path)
    }

    /// Finds a scheme by slug in `dirs` (first match wins), or loads `name`
    /// directly when it is a path to a `.yaml`/`.yml` file.
    pub fn find(name: &str, dirs: &[PathBuf]) -> Result<Self> {
        if name.contains('/') || name.ends_with(".yaml") || name.ends_with(".yml") {
            return Self::load(Path::new(name));
        }
        for dir in dirs {
            for ext in ["yaml", "yml"] {
                let path = dir.join(format!("{name}.{ext}"));
                if path.is_file() {
                    return Self::load(&path);
                }
            }
        }
        Err(Error::SchemeNotFound {
            name: name.to_string(),
            dirs: dirs
                .iter()
                .map(|dir| dir.display().to_string())
                .collect::<Vec<_>>()
                .join(", "),
        })
    }
}

/// Lists scheme slugs in `dirs`, sorted and without duplicates.
pub fn list(dirs: &[PathBuf]) -> Result<Vec<String>> {
    let mut slugs = std::collections::BTreeSet::new();
    for dir in dirs {
        let entries = match std::fs::read_dir(dir) {
            Ok(entries) => entries,
            Err(err) if err.kind() == std::io::ErrorKind::NotFound => continue,
            Err(source) => {
                return Err(Error::Io {
                    path: dir.clone(),
                    source,
                });
            }
        };
        for entry in entries {
            let path = entry.map_err(io_error(dir))?.path();
            let is_scheme = path
                .extension()
                .is_some_and(|ext| ext == "yaml" || ext == "yml");
            if let (true, Some(stem)) = (is_scheme, path.file_stem()) {
                slugs.insert(stem.to_string_lossy().into_owned());
            }
        }
    }
    Ok(slugs.into_iter().collect())
}

/// Normalizes `base0a`/`base0A` to `base0A`.
fn canonical_key(key: &str) -> Option<String> {
    let digits = key.strip_prefix("base")?;
    if digits.len() != 2 || !digits.bytes().all(|b| b.is_ascii_hexdigit()) {
        return None;
    }
    Some(format!("base{}", digits.to_ascii_uppercase()))
}

#[cfg(test)]
pub(crate) mod tests {
    use super::*;

    pub const GRUVBOX_DARK: &str = r##"
system: "base16"
name: "Gruvbox dark, hard"
author: "Dawid Kurek"
variant: "dark"
palette:
  base00: "#1d2021" # ----
  base01: "#3c3836"
  base02: "#504945"
  base03: "#665c54"
  base04: "#bdae93"
  base05: "#d5c4a1"
  base06: "#ebdbb2"
  base07: "#fbf1c7"
  base08: "#fb4934"
  base09: "#fe8019"
  base0A: "#fabd2f"
  base0B: "#b8bb26"
  base0C: "#8ec07c"
  base0D: "#83a598"
  base0E: "#d3869b"
  base0F: "#d65d0e"
"##;

    fn parse(yaml: &str) -> Result<Scheme> {
        Scheme::from_yaml("test", yaml, Path::new("test.yaml"))
    }

    #[test]
    fn parses_tinted_base16_scheme() {
        let scheme = parse(GRUVBOX_DARK).unwrap();
        assert_eq!(scheme.name, "Gruvbox dark, hard");
        assert_eq!(scheme.system, System::Base16);
        assert_eq!(scheme.polarity, Polarity::Dark);
        assert_eq!(scheme.palette.len(), 16);
        assert_eq!(scheme.palette["base0A"].hex(), "fabd2f");
    }

    #[test]
    fn parses_base24_and_infers_variant() {
        let mut yaml = String::from("system: base24\nname: Paper\npalette:\n");
        for key in System::Base24.keys() {
            yaml.push_str(&format!("  {}: \"eeeeee\"\n", key.to_lowercase()));
        }
        let scheme = parse(&yaml).unwrap();
        assert_eq!(scheme.system, System::Base24);
        assert_eq!(scheme.palette.len(), 24);
        assert_eq!(scheme.polarity, Polarity::Light);
    }

    #[test]
    fn rejects_incomplete_palette() {
        let yaml = GRUVBOX_DARK.replace("  base0F: \"#d65d0e\"\n", "");
        let err = parse(&yaml).unwrap_err().to_string();
        assert!(err.contains("missing `base0F`"), "{err}");
    }

    #[test]
    fn rejects_bad_hex() {
        let yaml = GRUVBOX_DARK.replace("#fb4934", "#fb49");
        assert!(parse(&yaml).is_err());
    }
}
