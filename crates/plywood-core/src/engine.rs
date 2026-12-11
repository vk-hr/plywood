//! The apply pipeline: resolve a scheme, record it, render targets, start
//! reloads.
//!
//! The generation pins a state (`pinnedState`, or the declared appearance).
//! Runtime changes are previews: they go to `previewPath` and show on screen
//! until `reset` or the next activation drops them. `pin` copies the state on
//! screen to the repo state file (`statePath`), and the next rebuild pins it.
//! With `autoPin`, every apply also writes the repo state file.
//!
//! The CLI calls this directly for now. The daemon will call the same code
//! once it exists.

use std::collections::BTreeMap;
use std::fmt;
use std::fs::{self, File, OpenOptions};
use std::io::ErrorKind;
use std::path::Path;

use crate::fonts::Role;
use crate::manifest::Manifest;
use crate::render;
use crate::scheme::{Polarity, Scheme};
use crate::semantic::{Hue, Semantic};
use crate::state::ThemeState;
use crate::target::Target;
use crate::{Error, Result, io_error, reload, write_atomic};

/// What to apply.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Request {
    /// Re-apply the state on screen: the preview, else the pinned state.
    Current,
    /// Apply a scheme by slug or path.
    Scheme(String),
    /// Apply the declared scheme for this polarity.
    SetPolarity(Polarity),
    /// Switch to the declared scheme for the other polarity.
    TogglePolarity,
    /// Use a declared font or candidate for a role. Keeps the scheme.
    Font(Role, String),
    /// Use a hue for the `accent` role. Keeps the scheme.
    Accent(Hue),
    /// Set or clear the wallpaper path. Keeps the scheme. `None` clears it.
    Wallpaper(Option<String>),
    /// Drop the preview and apply the pinned state.
    Reset,
}

/// Where the state on screen comes from.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Source {
    /// A runtime change the generation does not pin.
    Preview,
    /// The generation's pinned state file.
    Pinned,
    /// The declared appearance; the generation pins no state file.
    Declared,
}

impl fmt::Display for Source {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(match self {
            Self::Preview => "preview",
            Self::Pinned => "pinned",
            Self::Declared => "declared",
        })
    }
}

/// A theme state and where it comes from.
#[derive(Clone, Debug)]
pub struct Current {
    pub state: ThemeState,
    pub source: Source,
}

/// Result of an apply. Target failures do not stop other targets.
#[derive(Debug)]
pub struct Outcome {
    pub state: ThemeState,
    pub source: Source,
    /// Targets whose output changed. Unchanged targets are not rewritten or
    /// reloaded.
    pub updated: Vec<String>,
    pub reloads_started: usize,
    pub failures: Vec<Error>,
}

/// The state the current generation pins. Its fonts cover exactly the
/// declared roles, and it has an accent.
pub fn pinned_state(manifest: &Manifest) -> Result<Current> {
    if let Some(path) = &manifest.pinned_state {
        let state = ThemeState::load(path)?.ok_or_else(|| Error::Io {
            path: path.clone(),
            source: ErrorKind::NotFound.into(),
        })?;
        return Ok(Current {
            state: fit(state, manifest),
            source: Source::Pinned,
        });
    }
    let scheme = declared(manifest, manifest.appearance.polarity)?;
    Ok(Current {
        state: ThemeState::from_scheme(
            &scheme,
            manifest.appearance.wallpaper.clone(),
            manifest.fonts.declared(),
            manifest.appearance.accent,
        ),
        source: Source::Declared,
    })
}

/// The state on screen: the preview if there is one, else the pinned state.
pub fn current_state(manifest: &Manifest) -> Result<Current> {
    match ThemeState::load(&manifest.preview_path())? {
        Some(state) => Ok(Current {
            state: fit(state, manifest),
            source: Source::Preview,
        }),
        None => pinned_state(manifest),
    }
}

pub fn apply(manifest: &Manifest, request: &Request) -> Result<Outcome> {
    let _lock = lock(&manifest.rendered_dir())?;
    let pinned = pinned_state(manifest)?;
    let preview_path = manifest.preview_path();
    // A broken preview only blocks re-applying it. Other requests replace it.
    let preview = match ThemeState::load(&preview_path) {
        Ok(state) => state,
        Err(err) if *request != Request::Current => {
            tracing::warn!(error = %err, "ignoring unreadable preview");
            None
        }
        Err(err) => return Err(err),
    };
    let (base, origin) = match preview {
        Some(state) if *request != Request::Reset => {
            (fit(state, manifest), preview_path.display().to_string())
        }
        _ => (pinned.state.clone(), pinned_origin(manifest)),
    };
    let mut fonts = base.fonts.clone();
    let mut accent = base.accent.unwrap_or(manifest.appearance.accent);
    let scheme = match request {
        Request::Current | Request::Reset => base.to_scheme(&origin)?,
        Request::Font(role, name) => {
            if fonts.get(*role).is_none() {
                return Err(Error::FontRoleNotDeclared(*role));
            }
            if !manifest.fonts.choices().contains(&name.as_str()) {
                return Err(Error::FontNotCandidate(name.clone()));
            }
            fonts.set(*role, name.clone());
            base.to_scheme(&origin)?
        }
        Request::Accent(hue) => {
            accent = *hue;
            base.to_scheme(&origin)?
        }
        Request::Wallpaper(path) => {
            if let Some(path) = path {
                ThemeState::check_wallpaper(path)?;
            }
            base.to_scheme(&origin)?
        }
        Request::Scheme(name) => Scheme::find(name, &manifest.scheme_dirs)?,
        // Already in that polarity: keep a scheme chosen at runtime.
        Request::SetPolarity(polarity) if base.polarity == *polarity => base.to_scheme(&origin)?,
        Request::SetPolarity(polarity) => declared(manifest, *polarity)?,
        Request::TogglePolarity => declared(manifest, base.polarity.toggle())?,
    };
    let mut state = ThemeState::from_scheme(&scheme, base.wallpaper, fonts, accent);
    if let Request::Wallpaper(path) = request {
        state.wallpaper = path.clone();
    }
    let targets = manifest.targets()?;

    // Record before rendering: a failed write must leave rendered files alone.
    if manifest.auto_pin {
        state.save_to_repo(&manifest.state_path)?;
    }
    let source = if state == pinned.state {
        remove_preview(&preview_path)?;
        pinned.source
    } else {
        state.save(&preview_path)?;
        Source::Preview
    };

    let semantic = Semantic::resolve(&scheme, accent, &manifest.semantic);
    let mut vars = render::variables(&scheme);
    render::add_font_variables(&mut vars, &state.fonts, &manifest.fonts.sizes);
    render::add_semantic_variables(&mut vars, &state, &semantic);
    render::add_icon_variables(&mut vars, manifest.icons.as_ref(), state.polarity);
    let mut failures = Vec::new();
    let mut updated = Vec::new();
    for target in &targets {
        match render_target(target, &vars) {
            Ok(Some(reload)) => updated.push((target, reload)),
            Ok(None) => {}
            Err(err) => {
                tracing::warn!(target = %target.name, error = %err, "render failed");
                failures.push(err);
            }
        }
    }

    let mut reloads_started = 0;
    for (target, reload) in &updated {
        if reload.is_empty() {
            continue;
        }
        match reload::spawn(reload) {
            Ok(()) => reloads_started += 1,
            Err(err) => {
                tracing::warn!(target = %target.name, error = %err, "reload failed");
                failures.push(err);
            }
        }
    }

    let updated = updated.iter().map(|(t, _)| t.name.clone()).collect();
    Ok(Outcome {
        state,
        source,
        updated,
        reloads_started,
        failures,
    })
}

/// Writes the state on screen to the repo state file, so the next rebuild
/// pins it. Returns the state and whether the file changed.
pub fn pin(manifest: &Manifest) -> Result<(ThemeState, bool)> {
    let _lock = lock(&manifest.rendered_dir())?;
    let current = current_state(manifest)?;
    let changed = current.state.save_to_repo(&manifest.state_path)?;
    Ok((current.state, changed))
}

/// Fits a saved state to the manifest: fonts to the roles and fonts it
/// offers, and the declared accent when the state has none.
fn fit(mut state: ThemeState, manifest: &Manifest) -> ThemeState {
    let fonts = &manifest.fonts;
    state.fonts = state.fonts.within(&fonts.declared(), &fonts.choices());
    state.accent.get_or_insert(manifest.appearance.accent);
    state
}

fn declared(manifest: &Manifest, polarity: Polarity) -> Result<Scheme> {
    let name = manifest.appearance.scheme_for(polarity)?;
    Scheme::find(name, &manifest.scheme_dirs)
}

fn pinned_origin(manifest: &Manifest) -> String {
    manifest.pinned_state.as_ref().map_or_else(
        || "declared appearance".to_string(),
        |path| path.display().to_string(),
    )
}

fn remove_preview(path: &Path) -> Result<()> {
    match fs::remove_file(path) {
        Err(err) if err.kind() != ErrorKind::NotFound => Err(io_error(path)(err)),
        _ => Ok(()),
    }
}

/// Serializes applies across processes. The lock lives in the rendered dir,
/// not next to the state file, to keep the config repo clean.
fn lock(rendered_dir: &Path) -> Result<File> {
    fs::create_dir_all(rendered_dir).map_err(io_error(rendered_dir))?;
    let path = rendered_dir.join(".plywood.lock");
    let file = OpenOptions::new()
        .create(true)
        .write(true)
        .truncate(false)
        .open(&path)
        .map_err(io_error(&path))?;
    file.lock().map_err(io_error(&path))?;
    Ok(file)
}

/// Renders one target and its reload argv. Returns `None` when the output
/// already holds the result, so the file is not rewritten and the app is
/// not reloaded.
fn render_target(target: &Target, vars: &BTreeMap<String, String>) -> Result<Option<Vec<String>>> {
    let fail = |reason| Error::Target {
        target: target.name.clone(),
        reason,
    };
    let template = target.template.read()?;
    let text = render::render(&template, vars).map_err(fail)?;
    let reload = if target.reload_is_template {
        target
            .reload
            .iter()
            .map(|arg| render::render(arg, vars))
            .collect::<Result<Vec<_>, _>>()
            .map_err(fail)?
    } else {
        target.reload.clone()
    };
    if fs::read(&target.output).is_ok_and(|old| old == text.as_bytes()) {
        return Ok(None);
    }
    write_atomic(&target.output, text.as_bytes())?;
    Ok(Some(reload))
}
