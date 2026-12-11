//! Built-in targets and target resolution.
//!
//! The built-ins are a small test set. The full initial scope is in
//! `AGENTS.md`.

use std::path::{Component, Path, PathBuf};

use crate::manifest::TargetConfig;
use crate::{Error, Result, io_error};

/// A built-in target: template, output file name, and default reload argv.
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
        template: include_str!("../templates/kitty.conf.mustache"),
        // kitty >= 0.47.1 reloads its config and included files when they
        // change (`auto_reload_config`). A signal would also miss on NixOS,
        // where the process is named `.kitty-wrapped`.
        reload: &[],
    },
    Builtin {
        name: "btop",
        output: "btop.theme",
        template: include_str!("../templates/btop.theme.mustache"),
        // btop >= 1.3.1 reloads config and theme on SIGUSR2.
        reload: &["pkill", "-USR2", "-x", "btop"],
    },
    Builtin {
        name: "palette-json",
        output: "palette.json",
        template: include_str!("../templates/palette.json.mustache"),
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
    })
}
