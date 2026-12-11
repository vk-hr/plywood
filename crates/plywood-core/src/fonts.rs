//! Font roles, as in Stylix: the fonts a theme state sets.
//!
//! Only roles the user declares are themed. A preview may pick any declared
//! font or candidate; the Home Manager module installs all of them.

use std::fmt;

use serde::{Deserialize, Serialize};

/// A font role. Names match Stylix's `stylix.fonts.<role>`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Role {
    Monospace,
    SansSerif,
    Serif,
}

impl Role {
    pub const ALL: [Self; 3] = [Self::Monospace, Self::SansSerif, Self::Serif];

    /// The JSON key and Nix option name.
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Monospace => "monospace",
            Self::SansSerif => "sansSerif",
            Self::Serif => "serif",
        }
    }

    /// `sansSerif` or `sans-serif`.
    pub fn parse(name: &str) -> Option<Self> {
        match name {
            "monospace" => Some(Self::Monospace),
            "sansSerif" | "sans-serif" => Some(Self::SansSerif),
            "serif" => Some(Self::Serif),
            _ => None,
        }
    }

    /// The template variable holding this role's font name.
    pub fn variable(self) -> &'static str {
        match self {
            Self::Monospace => "font-monospace",
            Self::SansSerif => "font-sans-serif",
            Self::Serif => "font-serif",
        }
    }
}

impl fmt::Display for Role {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(self.as_str())
    }
}

/// Font family names by role. An unset role is not themed.
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
pub struct Fonts {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub monospace: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub sans_serif: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub serif: Option<String>,
}

impl Fonts {
    pub fn is_empty(&self) -> bool {
        Role::ALL.into_iter().all(|role| self.get(role).is_none())
    }

    pub fn get(&self, role: Role) -> Option<&str> {
        self.slot(role).as_deref()
    }

    pub fn set(&mut self, role: Role, name: String) {
        *self.slot_mut(role) = Some(name);
    }

    /// Keeps only the roles `declared` sets. A role whose font is missing,
    /// or no longer among `choices`, gets the declared font. A state saved
    /// under an older config then matches the current one, as the Home
    /// Manager module does for Stylix.
    pub fn within(&self, declared: &Self, choices: &[&str]) -> Self {
        let mut fonts = Self::default();
        for role in Role::ALL {
            if let Some(fallback) = declared.get(role) {
                let name = self
                    .get(role)
                    .filter(|name| choices.contains(name))
                    .unwrap_or(fallback);
                fonts.set(role, name.to_string());
            }
        }
        fonts
    }

    /// `(role, name)` for each set role.
    pub fn iter(&self) -> impl Iterator<Item = (Role, &str)> {
        Role::ALL
            .into_iter()
            .filter_map(|role| Some((role, self.get(role)?)))
    }

    fn slot(&self, role: Role) -> &Option<String> {
        match role {
            Role::Monospace => &self.monospace,
            Role::SansSerif => &self.sans_serif,
            Role::Serif => &self.serif,
        }
    }

    fn slot_mut(&mut self, role: Role) -> &mut Option<String> {
        match role {
            Role::Monospace => &mut self.monospace,
            Role::SansSerif => &mut self.sans_serif,
            Role::Serif => &mut self.serif,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn within_keeps_declared_roles_and_fills_gaps() {
        let declared = Fonts {
            monospace: Some("Mono A".into()),
            sans_serif: Some("Sans A".into()),
            serif: None,
        };
        let saved = Fonts {
            monospace: Some("Mono B".into()),
            sans_serif: None,
            serif: Some("Serif B".into()),
        };
        let choices = ["Mono A", "Sans A", "Mono B"];
        let fonts = saved.within(&declared, &choices);
        assert_eq!(fonts.get(Role::Monospace), Some("Mono B"));
        assert_eq!(fonts.get(Role::SansSerif), Some("Sans A"));
        assert_eq!(fonts.get(Role::Serif), None);
        // A font dropped from the candidates falls back to the declared one.
        let fonts = saved.within(&declared, &["Mono A", "Sans A"]);
        assert_eq!(fonts.get(Role::Monospace), Some("Mono A"));
        assert!(Fonts::default().within(&Fonts::default(), &[]).is_empty());
    }

    #[test]
    fn serializes_only_set_roles() {
        let fonts = Fonts {
            sans_serif: Some("Inter".into()),
            ..Fonts::default()
        };
        assert_eq!(
            serde_json::to_string(&fonts).unwrap(),
            r#"{"sansSerif":"Inter"}"#
        );
    }
}
