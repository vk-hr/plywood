//! Template rendering.
//!
//! Supports the variable subset of Mustache that tinted-theming templates
//! use: `{{var}}`, `{{{var}}}`, and `{{! comments }}`. Variable names follow
//! the tinted-theming builder spec (`base0A-hex`, `scheme-variant`, ...), so
//! a full Mustache engine can replace this without changing templates.
//! Sections are not supported yet. Unknown variables are errors.
//!
//! Font variables (`font-monospace`, `font-sans-serif`, `font-serif`,
//! `font-size-applications`, `-terminal`, `-desktop`, `-popups`) are
//! Plywood's own. They exist only when set, so
//! a template that needs an undeclared font fails with a clear error. So are
//! the semantic colors (`accent-hex`, `background-alt-hex`, `hue-red-hex`,
//! with the same channel variants as palette keys), `state-json` (the theme
//! on screen in Plywood's state schema), and `theme-json` (the same, plus
//! the resolved `semantic` colors).

use std::collections::BTreeMap;

use crate::fonts::Fonts;
use crate::manifest::{FontSizes, IconConfig};
use crate::scheme::{Polarity, Rgb, Scheme};
use crate::semantic::Semantic;
use crate::state::ThemeState;

/// Builds the template variables for a scheme.
pub fn variables(scheme: &Scheme) -> BTreeMap<String, String> {
    let mut vars = BTreeMap::new();
    let mut set = |key: String, value: String| vars.insert(key, value);
    set("scheme-name".into(), scheme.name.clone());
    set("scheme-author".into(), scheme.author.clone());
    set("scheme-slug".into(), scheme.slug.clone());
    set("scheme-system".into(), scheme.system.as_str().into());
    set("scheme-variant".into(), scheme.polarity.as_str().into());
    let light = scheme.polarity == Polarity::Light;
    set("scheme-is-light-variant".into(), light.to_string());
    set("scheme-is-dark-variant".into(), (!light).to_string());
    drop(set);
    for (key, color) in &scheme.palette {
        add_color(&mut vars, key, *color);
    }
    // Base16 schemes have no base10..base17. Emit the spec's fallbacks so
    // templates can use the bright ANSI slots either way.
    for i in 0x10..0x18 {
        let key = format!("base{i:02X}");
        if !vars.contains_key(&format!("{key}-hex"))
            && let Some(color) = scheme.color(&key)
        {
            add_color(&mut vars, &key, color);
        }
    }
    let prefer = if light { "prefer-light" } else { "prefer-dark" };
    vars.insert("color-scheme".into(), prefer.into());
    vars
}

/// `<name>-hex` and its per-channel variants, as the builder spec names
/// them for palette keys.
fn add_color(vars: &mut BTreeMap<String, String>, name: &str, color: Rgb) {
    let hex = color.hex();
    for (i, channel) in ["r", "g", "b"].into_iter().enumerate() {
        let value = color.0[i];
        vars.insert(
            format!("{name}-hex-{channel}"),
            hex[i * 2..i * 2 + 2].into(),
        );
        vars.insert(format!("{name}-rgb-{channel}"), value.to_string());
        vars.insert(
            format!("{name}-dec-{channel}"),
            format!("{:.4}", f64::from(value) / 255.0),
        );
    }
    vars.insert(format!("{name}-hex"), hex);
}

/// Adds the semantic colors, `state-json`, and `theme-json`.
pub fn add_semantic_variables(
    vars: &mut BTreeMap<String, String>,
    state: &ThemeState,
    semantic: &Semantic,
) {
    for (name, color) in semantic.variables() {
        add_color(vars, &name, color);
    }
    if let Some(accent) = state.accent {
        vars.insert("gnome-accent".into(), accent.gnome_accent().into());
    }
    // Blends the T3 Code theme uses: `percent` parts of the first key over
    // the second. Names are `blend-<fg>-<bg>-<percent>`.
    for (fg, bg, percent) in [
        ("base08", "base00", 20),
        ("base09", "base00", 20),
        ("base0D", "base00", 20),
        ("base0A", "base00", 40),
    ] {
        let Some(fg_color) = vars
            .get(&format!("{fg}-hex"))
            .and_then(|hex| Rgb::from_hex(hex))
        else {
            continue;
        };
        let Some(bg_color) = vars
            .get(&format!("{bg}-hex"))
            .and_then(|hex| Rgb::from_hex(hex))
        else {
            continue;
        };
        add_color(
            vars,
            &format!("blend-{fg}-{bg}-{percent}"),
            fg_color.mix(bg_color, percent),
        );
    }
    #[derive(serde::Serialize)]
    struct Theme<'a> {
        #[serde(flatten)]
        state: &'a ThemeState,
        semantic: &'a Semantic,
    }
    vars.insert("state-json".into(), state.to_json());
    let theme = Theme { state, semantic };
    let mut json = serde_json::to_string_pretty(&theme).expect("theme serializes");
    json.push('\n');
    vars.insert("theme-json".into(), json);
}

/// Adds the font variables for the set roles and sizes.
pub fn add_font_variables(vars: &mut BTreeMap<String, String>, fonts: &Fonts, sizes: &FontSizes) {
    for (role, name) in fonts.iter() {
        vars.insert(role.variable().into(), name.into());
    }
    for (name, size) in sizes.iter() {
        vars.insert(format!("font-size-{name}"), size.to_string());
    }
}

/// Adds `icon-theme`: the declared icon theme for `polarity`, when icons
/// are declared.
pub fn add_icon_variables(
    vars: &mut BTreeMap<String, String>,
    icons: Option<&IconConfig>,
    polarity: Polarity,
) {
    if let Some(icons) = icons {
        vars.insert("icon-theme".into(), icons.for_polarity(polarity).into());
    }
}

/// Renders `template` with `vars`. Returns a readable reason on failure.
pub fn render(template: &str, vars: &BTreeMap<String, String>) -> Result<String, String> {
    let mut out = String::with_capacity(template.len());
    let mut rest = template;
    while let Some(start) = rest.find("{{") {
        out.push_str(&rest[..start]);
        let tag = &rest[start..];
        let (inner, len) = if let Some(body) = tag.strip_prefix("{{{") {
            let end = body.find("}}}").ok_or("unclosed `{{{`")?;
            (&body[..end], end + 6)
        } else {
            let end = tag[2..].find("}}").ok_or("unclosed `{{`")?;
            (&tag[2..2 + end], end + 4)
        };
        let name = inner.trim();
        match name.chars().next() {
            Some('!') => {}
            Some('#' | '^' | '/' | '>' | '=' | '&') => {
                return Err(format!("unsupported Mustache tag `{{{{{name}}}}}`"));
            }
            _ => out.push_str(
                vars.get(name)
                    .ok_or_else(|| format!("unknown variable `{name}`"))?,
            ),
        }
        rest = &tag[len..];
    }
    out.push_str(rest);
    Ok(out)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::scheme::tests::GRUVBOX_DARK;
    use crate::semantic::{Hue, SemanticConfig};
    use crate::target::BUILTINS;
    use std::path::Path;

    fn gruvbox_vars() -> BTreeMap<String, String> {
        let scheme = Scheme::from_yaml("gruvbox", GRUVBOX_DARK, Path::new("g.yaml")).unwrap();
        let mut vars = variables(&scheme);
        let fonts = Fonts {
            monospace: Some("Iosevka".into()),
            sans_serif: Some("Inter".into()),
            serif: None,
        };
        let sizes = FontSizes {
            applications: Some(11.5),
            terminal: Some(12.0),
            ..FontSizes::default()
        };
        add_font_variables(&mut vars, &fonts, &sizes);
        let state = ThemeState::from_scheme(&scheme, None, fonts, Hue::Blue);
        let semantic = Semantic::resolve(&scheme, Hue::Blue, &SemanticConfig::default());
        add_semantic_variables(&mut vars, &state, &semantic);
        let icons = IconConfig {
            dark: "Papirus-Dark".into(),
            light: "Papirus".into(),
        };
        add_icon_variables(&mut vars, Some(&icons), Polarity::Dark);
        vars
    }

    #[test]
    fn substitutes_variables() {
        let vars = gruvbox_vars();
        let out = render(
            "bg #{{base00-hex}} {{{ scheme-variant }}}{{! note }}",
            &vars,
        );
        assert_eq!(out.unwrap(), "bg #1d2021 dark");
        assert_eq!(vars["base0A-rgb-r"], "250");
        assert_eq!(vars["base0A-hex-g"], "bd");
        assert_eq!(vars["font-sans-serif"], "Inter");
        assert_eq!(vars["font-size-applications"], "11.5");
        assert_eq!(vars["font-size-terminal"], "12");
        assert!(!vars.contains_key("font-size-popups"));
        assert!(!vars.contains_key("font-serif"));
        assert_eq!(vars["accent-hex"], "83a598");
        assert_eq!(vars["background-alt-hex-r"], "3c");
        assert_eq!(vars["hue-red-dec-g"], vars["base08-dec-g"]);
        // Base16 has no bright red; the spec maps it back to base08.
        assert_eq!(vars["base12-hex"], vars["base08-hex"]);
        assert_eq!(vars["hue-red-bright-hex"], vars["base08-hex"]);
        assert_eq!(vars["color-scheme"], "prefer-dark");
        assert_eq!(vars["gnome-accent"], "blue");
        let theme: serde_json::Value = serde_json::from_str(&vars["theme-json"]).unwrap();
        assert_eq!(theme["accent"], "blue");
        assert_eq!(theme["semantic"]["foregroundMuted"], "665c54");
    }

    #[test]
    fn rejects_unknown_variables_and_sections() {
        let vars = gruvbox_vars();
        assert!(
            render("{{base99-hex}}", &vars)
                .unwrap_err()
                .contains("base99-hex")
        );
        assert!(render("{{#x}}{{/x}}", &vars).is_err());
        assert!(render("{{base00-hex", &vars).is_err());
    }

    #[test]
    fn icon_theme_follows_the_polarity() {
        let icons = IconConfig {
            dark: "Papirus-Dark".into(),
            light: "Papirus".into(),
        };
        let mut vars = BTreeMap::new();
        add_icon_variables(&mut vars, None, Polarity::Dark);
        assert!(!vars.contains_key("icon-theme"));
        add_icon_variables(&mut vars, Some(&icons), Polarity::Light);
        assert_eq!(vars["icon-theme"], "Papirus");
        let gtk = BUILTINS.iter().find(|b| b.name == "gtk-icons").unwrap();
        assert_eq!(render(gtk.template, &vars).unwrap(), "Papirus\n");
        assert_eq!(render(gtk.reload[3], &vars).unwrap(), "'Papirus'");
    }

    #[test]
    fn gtk_css_covers_libadwaita_colors() {
        let gtk = BUILTINS.iter().find(|b| b.name == "gtk").unwrap();
        let out = render(gtk.template, &gruvbox_vars()).unwrap();
        // Colors a preview must reach; Stylix defines them too, so a gap
        // leaves them at the pinned values.
        for name in [
            "dialog_bg_color",
            "sidebar_bg_color",
            "headerbar_backdrop_color",
            "blue_3",
            "dark_5",
        ] {
            assert!(out.contains(&format!("@define-color {name} ")), "{name}");
        }
        // rgba() takes 0-255 channels: base01 3c3836.
        assert!(out.contains("headerbar_border_color rgba(60, 56, 54, 0.7)"));
    }

    #[test]
    fn obsidian_uses_stylix_base_colors() {
        let vars = gruvbox_vars();
        let template = crate::target::builtin("obsidian").unwrap().template;
        let css = render(template, &vars).unwrap();
        for (key, slots) in [
            ("base00", &["00", "05", "10"][..]),
            ("base01", &["20", "25"]),
            ("base02", &["30", "35"]),
            ("base03", &["40", "50"]),
            ("base04", &["60", "70"]),
            ("base05", &["100"]),
        ] {
            let hex = &vars[&format!("{key}-hex")];
            for slot in slots {
                let declaration = format!("--color-base-{slot}: #{hex};");
                assert!(css.contains(&declaration), "missing {declaration}");
            }
        }
    }

    #[test]
    fn builtin_templates_and_reloads_render() {
        let vars = gruvbox_vars();
        for builtin in BUILTINS {
            let out = render(builtin.template, &vars)
                .unwrap_or_else(|err| panic!("{}: {err}", builtin.name));
            let fonts = builtin.name.ends_with("-font");
            // These record a word, not a palette color.
            let word = matches!(
                builtin.name,
                "gtk-scheme" | "gtk-accent" | "gtk-icons" | "niri-layout"
            );
            // Color targets use base0D (gruvbox `83a598`).
            assert_eq!(out.contains("83a598"), !fonts && !word, "{}", builtin.name);
            if builtin.output.ends_with(".json") {
                serde_json::from_str::<serde_json::Value>(&out)
                    .unwrap_or_else(|err| panic!("{}: invalid JSON: {err}", builtin.name));
            }
            for arg in builtin.reload {
                render(arg, &vars).unwrap_or_else(|err| panic!("{}: {err}", builtin.name));
            }
        }
    }
}
