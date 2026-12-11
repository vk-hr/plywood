//! Semantic colors: named roles over the palette.
//!
//! Templates for new apps name what a color is for (`background`, `border`,
//! `accent`) instead of a palette slot. Each role maps to a palette key; the
//! manifest may remap it, and the remap follows every scheme. The accent is a
//! hue, chosen at runtime (`plywood accent set`) and kept in the theme state.

use std::collections::BTreeMap;
use std::fmt;

use serde::{Deserialize, Serialize};

use crate::scheme::{Rgb, Scheme};

/// A hue: one of the Base16 accent slots `base08`..`base0F`.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Hue {
    Red,
    Orange,
    Yellow,
    Green,
    Cyan,
    #[default]
    Blue,
    Purple,
    Brown,
}

impl Hue {
    pub const ALL: [Self; 8] = [
        Self::Red,
        Self::Orange,
        Self::Yellow,
        Self::Green,
        Self::Cyan,
        Self::Blue,
        Self::Purple,
        Self::Brown,
    ];

    pub fn as_str(self) -> &'static str {
        match self {
            Self::Red => "red",
            Self::Orange => "orange",
            Self::Yellow => "yellow",
            Self::Green => "green",
            Self::Cyan => "cyan",
            Self::Blue => "blue",
            Self::Purple => "purple",
            Self::Brown => "brown",
        }
    }

    /// The palette key this hue uses unless the manifest remaps it.
    pub fn default_key(self) -> &'static str {
        match self {
            Self::Red => "base08",
            Self::Orange => "base09",
            Self::Yellow => "base0A",
            Self::Green => "base0B",
            Self::Cyan => "base0C",
            Self::Blue => "base0D",
            Self::Purple => "base0E",
            Self::Brown => "base0F",
        }
    }

    pub fn parse(name: &str) -> Option<Self> {
        Self::ALL.into_iter().find(|hue| hue.as_str() == name)
    }

    /// Base24's bright ANSI slot for this hue, when the spec has one.
    pub fn bright_key(self) -> Option<&'static str> {
        match self {
            Self::Red => Some("base12"),
            Self::Yellow => Some("base13"),
            Self::Green => Some("base14"),
            Self::Cyan => Some("base15"),
            Self::Blue => Some("base16"),
            Self::Purple => Some("base17"),
            Self::Orange | Self::Brown => None,
        }
    }

    /// Nearest GNOME named accent (`org.gnome.desktop.interface` `accent-color`).
    /// Brown has no match; slate is the neutral one.
    pub fn gnome_accent(self) -> &'static str {
        match self {
            Self::Red => "red",
            Self::Orange => "orange",
            Self::Yellow => "yellow",
            Self::Green => "green",
            Self::Cyan => "teal",
            Self::Blue => "blue",
            Self::Purple => "purple",
            Self::Brown => "slate",
        }
    }
}

impl fmt::Display for Hue {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(self.as_str())
    }
}

/// Roles and their default palette keys. `accent` is not listed: it is a
/// hue. Names and defaults match the Nix options.
pub const ROLES: [(&str, &str); 13] = [
    ("background", "base00"),
    ("backgroundAlt", "base01"),
    ("selection", "base02"),
    ("border", "base03"),
    ("foreground", "base05"),
    ("foregroundAlt", "base04"),
    ("foregroundMuted", "base03"),
    ("foregroundOnAccent", "base00"),
    ("error", "base08"),
    ("urgent", "base09"),
    ("warning", "base0A"),
    ("success", "base0B"),
    ("info", "base0D"),
];

/// Remaps from the manifest: role or hue name to a palette key.
#[derive(Clone, Debug, Default, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct SemanticConfig {
    #[serde(default)]
    pub roles: BTreeMap<String, String>,
    #[serde(default)]
    pub hues: BTreeMap<Hue, String>,
}

impl SemanticConfig {
    /// Checks role names and palette keys. Returns a readable reason.
    pub fn validate(&mut self) -> Result<(), String> {
        for (role, key) in &mut self.roles {
            if !ROLES.iter().any(|(name, _)| name == role) {
                return Err(format!("unknown semantic role `{role}`"));
            }
            *key = palette_key(key)?;
        }
        for key in self.hues.values_mut() {
            *key = palette_key(key)?;
        }
        Ok(())
    }
}

/// `base00`..`base17`, normalized to `base0A` case.
fn palette_key(key: &str) -> Result<String, String> {
    let digits = key.strip_prefix("base").unwrap_or_default();
    let hex = digits.len() == 2 && digits.bytes().all(|b| b.is_ascii_hexdigit());
    match u8::from_str_radix(digits, 16) {
        Ok(n) if hex && n < 0x18 => Ok(format!("base{n:02X}")),
        _ => Err(format!("`{key}` is not a palette key (`base00`..`base17`)")),
    }
}

/// Resolved semantic colors for one scheme, accent, and config.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct Semantic {
    /// Roles and `accent`, by name.
    #[serde(flatten, serialize_with = "hex_map")]
    pub roles: BTreeMap<&'static str, Rgb>,
    #[serde(serialize_with = "hex_map")]
    pub hues: BTreeMap<&'static str, Rgb>,
    /// Bright ANSI colors, keyed by hue name. Derived, so theme JSON omits them.
    #[serde(skip)]
    pub bright: BTreeMap<&'static str, Rgb>,
}

impl Semantic {
    pub fn resolve(scheme: &Scheme, accent: Hue, config: &SemanticConfig) -> Self {
        let hues: BTreeMap<_, _> = Hue::ALL
            .into_iter()
            .map(|hue| {
                let key = config
                    .hues
                    .get(&hue)
                    .map_or(hue.default_key(), String::as_str);
                (hue.as_str(), color(scheme, key))
            })
            .collect();
        let mut roles: BTreeMap<_, _> = ROLES
            .into_iter()
            .map(|(role, default)| {
                let key = config.roles.get(role).map_or(default, String::as_str);
                (role, color(scheme, key))
            })
            .collect();
        roles.insert("accent", hues[accent.as_str()]);
        let bright = Hue::ALL
            .into_iter()
            .filter_map(|hue| {
                hue.bright_key()
                    .map(|key| (hue.as_str(), color(scheme, key)))
            })
            .collect();
        Self {
            roles,
            hues,
            bright,
        }
    }

    /// `(template variable prefix, color)` for each role and hue:
    /// `background-alt`, `accent`, `hue-red`, `hue-red-bright`, ...
    pub fn variables(&self) -> impl Iterator<Item = (String, Rgb)> + '_ {
        let roles = self.roles.iter().map(|(name, rgb)| (kebab(name), *rgb));
        let hues = self
            .hues
            .iter()
            .map(|(name, rgb)| (format!("hue-{name}"), *rgb));
        let bright = self
            .bright
            .iter()
            .map(|(name, rgb)| (format!("hue-{name}-bright"), *rgb));
        roles.chain(hues).chain(bright)
    }
}

/// A palette color, with [`Scheme::color`]'s Base24 fallbacks.
fn color(scheme: &Scheme, key: &str) -> Rgb {
    scheme
        .color(key)
        .expect("validated palette has every Base16 key")
}

fn kebab(name: &str) -> String {
    let mut out = String::with_capacity(name.len() + 4);
    for c in name.chars() {
        if c.is_ascii_uppercase() {
            out.push('-');
            out.push(c.to_ascii_lowercase());
        } else {
            out.push(c);
        }
    }
    out
}

fn hex_map<S: serde::Serializer>(
    map: &BTreeMap<&'static str, Rgb>,
    serializer: S,
) -> Result<S::Ok, S::Error> {
    serializer.collect_map(map.iter().map(|(name, rgb)| (name, rgb.hex())))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::scheme::tests::GRUVBOX_DARK;
    use std::path::Path;

    fn gruvbox() -> Scheme {
        Scheme::from_yaml("gruvbox", GRUVBOX_DARK, Path::new("g.yaml")).unwrap()
    }

    #[test]
    fn resolves_defaults_accent_and_remaps() {
        let scheme = gruvbox();
        let semantic = Semantic::resolve(&scheme, Hue::Blue, &SemanticConfig::default());
        assert_eq!(semantic.roles["background"].hex(), "1d2021");
        assert_eq!(semantic.roles["border"].hex(), "665c54");
        assert_eq!(semantic.roles["accent"].hex(), "83a598");
        assert_eq!(semantic.hues["brown"].hex(), "d65d0e");

        let mut config: SemanticConfig = serde_json::from_str(
            r#"{ "roles": { "border": "base02" }, "hues": { "purple": "base0f", "red": "base12" } }"#,
        )
        .unwrap();
        config.validate().unwrap();
        let semantic = Semantic::resolve(&scheme, Hue::Purple, &config);
        assert_eq!(semantic.roles["border"].hex(), "504945");
        // The accent follows its hue's remap.
        assert_eq!(semantic.roles["accent"].hex(), "d65d0e");
        // Base24's bright red falls back to base08 in a Base16 scheme.
        assert_eq!(semantic.hues["red"].hex(), "fb4934");

        let vars: BTreeMap<_, _> = semantic.variables().collect();
        assert!(vars.contains_key("foreground-on-accent"));
        assert!(vars.contains_key("hue-cyan"));
        let json = serde_json::to_value(&semantic).unwrap();
        assert_eq!(json["backgroundAlt"], "3c3836");
        assert_eq!(json["hues"]["green"], "b8bb26");
    }

    #[test]
    fn rejects_unknown_roles_and_keys() {
        let check = |json: &str| {
            let mut config: SemanticConfig = serde_json::from_str(json).unwrap();
            config.validate()
        };
        assert!(check(r#"{ "roles": { "borders": "base02" } }"#).is_err());
        assert!(check(r#"{ "roles": { "border": "base18" } }"#).is_err());
        assert!(check(r##"{ "roles": { "border": "#504945" } }"##).is_err());
        assert!(check(r#"{ "roles": { "border": "base0a" } }"#).is_ok());
        assert!(
            serde_json::from_str::<SemanticConfig>(r#"{ "hues": { "pink": "base08" } }"#).is_err()
        );
    }
}
