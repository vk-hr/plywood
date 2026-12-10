//! The apply pipeline: resolve a scheme, render targets, persist state,
//! start reloads.
//!
//! The CLI calls this directly for now. The daemon will call the same code
//! once it exists.

use crate::manifest::Manifest;
use crate::render;
use crate::scheme::{Polarity, Scheme};
use crate::state::ThemeState;
use crate::target::Target;
use crate::{Error, Result, io_error, reload, write_atomic};
use std::fs::{self, File, OpenOptions};
use std::path::Path;

/// What to apply.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Request {
    /// Re-apply the recorded state, or the declared appearance if none.
    Current,
    /// Apply a scheme by slug or path.
    Scheme(String),
    /// Apply the declared scheme for this polarity.
    SetPolarity(Polarity),
    /// Switch to the declared scheme for the other polarity.
    TogglePolarity,
}

/// Result of an apply. Target failures do not stop other targets.
#[derive(Debug)]
pub struct Outcome {
    pub state: ThemeState,
    pub rendered: Vec<String>,
    pub reloads_started: usize,
    pub failures: Vec<Error>,
}

/// Loads the recorded state, if any.
pub fn current_state(manifest: &Manifest) -> Result<Option<ThemeState>> {
    ThemeState::load(&manifest.state_path)
}

pub fn apply(manifest: &Manifest, request: &Request) -> Result<Outcome> {
    let _lock = lock(&manifest.rendered_dir())?;
    // A broken state file only blocks re-applying it. Explicit requests
    // replace it.
    let previous = match current_state(manifest) {
        Ok(state) => state,
        Err(err) if *request != Request::Current => {
            tracing::warn!(error = %err, "ignoring unreadable state file");
            None
        }
        Err(err) => return Err(err),
    };
    let declared = |polarity: Polarity| {
        let name = manifest.appearance.scheme_for(polarity)?;
        Scheme::find(name, &manifest.scheme_dirs)
    };
    let recorded = |state: &ThemeState| state.to_scheme(&manifest.state_path);
    let scheme = match (request, &previous) {
        (Request::Current, Some(state)) => recorded(state)?,
        (Request::Current, None) => declared(manifest.appearance.polarity)?,
        (Request::Scheme(name), _) => Scheme::find(name, &manifest.scheme_dirs)?,
        // Already in that polarity: keep a scheme chosen at runtime.
        (Request::SetPolarity(polarity), Some(state)) if state.polarity == *polarity => {
            recorded(state)?
        }
        (Request::SetPolarity(polarity), _) => declared(*polarity)?,
        (Request::TogglePolarity, state) => {
            let current = state
                .as_ref()
                .map_or(manifest.appearance.polarity, |state| state.polarity);
            declared(current.toggle())?
        }
    };
    let wallpaper = previous.and_then(|state| state.wallpaper);
    let state = ThemeState::from_scheme(&scheme, wallpaper);
    let targets = manifest.targets()?;

    let vars = render::variables(&scheme);
    let mut failures = Vec::new();
    let mut rendered = Vec::new();
    for target in &targets {
        match render_target(target, &vars) {
            Ok(()) => rendered.push(target),
            Err(err) => {
                tracing::warn!(target = %target.name, error = %err, "render failed");
                failures.push(err);
            }
        }
    }

    state.save(&manifest.state_path)?;

    let mut reloads_started = 0;
    for target in &rendered {
        if target.reload.is_empty() {
            continue;
        }
        match reload::spawn(&target.reload) {
            Ok(()) => reloads_started += 1,
            Err(err) => {
                tracing::warn!(target = %target.name, error = %err, "reload failed");
                failures.push(err);
            }
        }
    }

    let rendered = rendered.iter().map(|t| t.name.clone()).collect();
    Ok(Outcome {
        state,
        rendered,
        reloads_started,
        failures,
    })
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

fn render_target(target: &Target, vars: &std::collections::BTreeMap<String, String>) -> Result<()> {
    let template = target.template.read()?;
    let text = render::render(&template, vars).map_err(|reason| Error::Target {
        target: target.name.clone(),
        reason,
    })?;
    write_atomic(&target.output, text.as_bytes())
}
