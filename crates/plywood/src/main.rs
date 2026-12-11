//! `plywood` command-line entry point. Every layer is a subcommand.

use std::path::{Path, PathBuf};
use std::process::ExitCode;

mod output;

use clap::{Parser, Subcommand, ValueEnum};
use plywood_core::engine::{self, Request, Source};
use plywood_core::fonts::Role;
use plywood_core::ipc::{self, ApplyResult, PinResult};
use plywood_core::manifest::Manifest;
use plywood_core::scheme::{self, Polarity};
use plywood_core::semantic::Hue;
use plywood_core::state::ThemeState;
use plywood_core::target::TemplateSource;
use plywood_core::{Error, Result};
use tracing_subscriber::EnvFilter;
use tracing_subscriber::filter::LevelFilter;

/// Live theming daemon and CLI for NixOS and Home Manager.
#[derive(Debug, Parser)]
#[command(version, about, long_about = None, propagate_version = true)]
struct Cli {
    /// Manifest path [default: $XDG_CONFIG_HOME/plywood/manifest.json].
    #[arg(long, global = true, env = "PLYWOOD_MANIFEST", value_name = "PATH")]
    manifest: Option<PathBuf>,

    #[command(subcommand)]
    command: Command,
}

#[derive(Debug, Subcommand)]
enum Command {
    /// Preview a scheme: render targets and reload apps. No rebuild needed.
    Apply {
        /// Scheme slug or path. When omitted, re-applies the state on screen.
        scheme: Option<String>,
    },
    /// Preview the other polarity.
    Polarity {
        #[command(subcommand)]
        action: PolarityAction,
    },
    /// Preview fonts.
    Font {
        #[command(subcommand)]
        action: FontAction,
    },
    /// Preview the accent hue.
    Accent {
        #[command(subcommand)]
        action: AccentAction,
    },
    /// Preview a wallpaper path. Does not extract a palette.
    Wallpaper {
        #[command(subcommand)]
        action: WallpaperAction,
    },
    /// Write the state on screen to the repo state file. The next rebuild
    /// pins it.
    Pin,
    /// Drop the preview and apply the state pinned by this generation.
    Reset,
    /// Show the state on screen and where it comes from.
    Status {
        /// Print the state as JSON.
        #[arg(long)]
        json: bool,
    },
    /// Inspect available schemes.
    Scheme {
        #[command(subcommand)]
        action: SchemeAction,
    },
    /// Inspect enabled targets.
    Target {
        #[command(subcommand)]
        action: TargetAction,
    },
    /// Run the theme daemon.
    Daemon,
    /// Talk to a running daemon.
    Ipc {
        #[command(subcommand)]
        action: IpcAction,
    },
}

#[derive(Debug, Subcommand)]
enum PolarityAction {
    /// Switch to the declared scheme for the other polarity.
    Toggle,
    /// Switch to the declared scheme for a polarity.
    Set { polarity: PolarityArg },
}

#[derive(Clone, Copy, Debug, ValueEnum)]
enum PolarityArg {
    Dark,
    Light,
}

impl From<PolarityArg> for Polarity {
    fn from(arg: PolarityArg) -> Self {
        match arg {
            PolarityArg::Dark => Self::Dark,
            PolarityArg::Light => Self::Light,
        }
    }
}

#[derive(Debug, Subcommand)]
enum FontAction {
    /// List the fonts a preview may pick: declared fonts and candidates.
    List,
    /// Use an installed font for a role.
    Set { role: RoleArg, name: String },
}

#[derive(Clone, Copy, Debug, ValueEnum)]
enum RoleArg {
    Monospace,
    /// Spelled as in `status` and the Nix options.
    #[value(name = "sansSerif", alias = "sans-serif")]
    SansSerif,
    Serif,
}

impl From<RoleArg> for Role {
    fn from(arg: RoleArg) -> Self {
        match arg {
            RoleArg::Monospace => Self::Monospace,
            RoleArg::SansSerif => Self::SansSerif,
            RoleArg::Serif => Self::Serif,
        }
    }
}

#[derive(Debug, Subcommand)]
enum AccentAction {
    /// Use a hue for the `accent` role.
    Set { hue: HueArg },
}

#[derive(Clone, Copy, Debug, ValueEnum)]
enum HueArg {
    Red,
    Orange,
    Yellow,
    Green,
    Cyan,
    Blue,
    Purple,
    Brown,
}

impl From<HueArg> for Hue {
    fn from(arg: HueArg) -> Self {
        match arg {
            HueArg::Red => Self::Red,
            HueArg::Orange => Self::Orange,
            HueArg::Yellow => Self::Yellow,
            HueArg::Green => Self::Green,
            HueArg::Cyan => Self::Cyan,
            HueArg::Blue => Self::Blue,
            HueArg::Purple => Self::Purple,
            HueArg::Brown => Self::Brown,
        }
    }
}

#[derive(Debug, Subcommand)]
enum WallpaperAction {
    /// Store an absolute path, or the canonical path of an existing file.
    Set { path: PathBuf },
    /// Clear the wallpaper path.
    Clear,
}

#[derive(Debug, Subcommand)]
enum SchemeAction {
    /// List scheme slugs from the manifest's scheme directories.
    List,
}

#[derive(Debug, Subcommand)]
enum TargetAction {
    /// List enabled targets with their output files and reload commands.
    List,
}

#[derive(Debug, Subcommand)]
enum IpcAction {
    /// Send one JSON request and print the reply.
    Send { request: String },
    /// Print theme change events as they happen.
    Subscribe,
}

fn main() -> ExitCode {
    init_tracing();
    let cli = Cli::parse();
    match run(cli) {
        Ok(code) => code,
        Err(err) => {
            eprintln!("plywood: {err}");
            ExitCode::FAILURE
        }
    }
}

fn run(cli: Cli) -> Result<ExitCode> {
    tracing::debug!(command = ?cli.command, "dispatching");
    let path = manifest_path(cli.manifest);
    match cli.command {
        Command::Daemon => {
            plywood_core::daemon::run(&path)?;
            Ok(ExitCode::SUCCESS)
        }
        Command::Ipc {
            action: IpcAction::Send { request },
        } => ipc_send(&path, &request),
        Command::Ipc {
            action: IpcAction::Subscribe,
        } => subscribe(&path),
        Command::Font {
            action: FontAction::List,
        } => list_fonts(&Manifest::load(&path)?),
        Command::Scheme {
            action: SchemeAction::List,
        } => {
            for slug in scheme::list(&Manifest::load(&path)?.scheme_dirs)? {
                outln!("{slug}");
            }
            Ok(ExitCode::SUCCESS)
        }
        Command::Target {
            action: TargetAction::List,
        } => list_targets(&Manifest::load(&path)?),
        Command::Status { json } => status(&Manifest::load(&path)?, json),
        Command::Pin => pin(&path, &Manifest::load(&path)?),
        command => {
            let request = request_of(command)?;
            mutate(&path, &Manifest::load(&path)?, &request)
        }
    }
}

fn request_of(command: Command) -> Result<Request> {
    Ok(match command {
        Command::Apply { scheme } => scheme.map_or(Request::Current, Request::Scheme),
        Command::Polarity {
            action: PolarityAction::Toggle,
        } => Request::TogglePolarity,
        Command::Polarity {
            action: PolarityAction::Set { polarity },
        } => Request::SetPolarity(polarity.into()),
        Command::Font {
            action: FontAction::Set { role, name },
        } => Request::Font(role.into(), name),
        Command::Accent {
            action: AccentAction::Set { hue },
        } => Request::Accent(hue.into()),
        Command::Wallpaper {
            action: WallpaperAction::Set { path },
        } => Request::Wallpaper(Some(wallpaper_path(&path)?)),
        Command::Wallpaper {
            action: WallpaperAction::Clear,
        } => Request::Wallpaper(None),
        Command::Reset => Request::Reset,
        other => return Err(Error::Ipc(format!("not a theme change: {other:?}"))),
    })
}

/// Absolute path. An existing relative path is canonicalized; a missing one
/// must already be absolute, so a later pin does not depend on the cwd.
fn wallpaper_path(path: &Path) -> Result<String> {
    let absolute = if path.is_absolute() {
        path.to_path_buf()
    } else if path.exists() {
        path.canonicalize().map_err(|source| Error::Io {
            path: path.to_path_buf(),
            source,
        })?
    } else {
        return Err(Error::Wallpaper {
            path: path.display().to_string(),
            reason: "must be absolute, or an existing file",
        });
    };
    let text = absolute.to_string_lossy().into_owned();
    ThemeState::check_wallpaper(&text)?;
    Ok(text)
}

fn manifest_path(path: Option<PathBuf>) -> PathBuf {
    let path = path
        .or_else(Manifest::default_path)
        .unwrap_or_else(|| PathBuf::from("manifest.json"));
    path.canonicalize().unwrap_or(path)
}

/// Uses the daemon when one is listening, so subscribers see the change.
/// Otherwise runs the engine in this process.
fn mutate(path: &Path, manifest: &Manifest, request: &Request) -> Result<ExitCode> {
    let call = ipc::call_of(request)?;
    match ipc::try_roundtrip(path, &call)? {
        Some(reply) => Ok(print_apply(&reply.parse(path)?)),
        None => {
            let outcome = engine::apply(manifest, request)?;
            let result = ipc::apply_result(request, &outcome, manifest.targets.len());
            Ok(print_apply(&result))
        }
    }
}

fn print_apply(result: &ApplyResult) -> ExitCode {
    let reloads = result.reloads_started;
    outln!(
        "applied {}: updated {}/{} targets, started {reloads} {}",
        result.what,
        result.updated,
        result.total,
        if reloads == 1 { "reload" } else { "reloads" },
    );
    for err in &result.failures {
        eprintln!("plywood: {err}");
    }
    if result.failures.is_empty() {
        ExitCode::SUCCESS
    } else {
        ExitCode::FAILURE
    }
}

fn pin(path: &Path, manifest: &Manifest) -> Result<ExitCode> {
    let result = match ipc::try_roundtrip(path, &ipc::Call::Pin)? {
        Some(reply) => reply.parse(path)?,
        None => {
            let (state, changed) = engine::pin(manifest)?;
            PinResult {
                scheme: state.scheme,
                path: manifest.state_path.display().to_string(),
                changed,
            }
        }
    };
    if result.changed {
        outln!(
            "pinned {} to {}; rebuild to make it part of the generation",
            result.scheme,
            result.path
        );
    } else {
        outln!("{} already holds {}", result.path, result.scheme);
    }
    Ok(ExitCode::SUCCESS)
}

fn ipc_send(manifest: &Path, request: &str) -> Result<ExitCode> {
    let line = ipc::send_raw(manifest, request)?;
    outln!("{line}");
    Ok(ExitCode::SUCCESS)
}

fn subscribe(manifest: &Path) -> Result<ExitCode> {
    ipc::each_line(manifest, |line| outln!("{line}"))?;
    Ok(ExitCode::SUCCESS)
}

fn status(manifest: &Manifest, json: bool) -> Result<ExitCode> {
    let current = engine::current_state(manifest)?;
    let state = &current.state;
    if json {
        output::write_stdout(format_args!("{}", state.to_json()));
        return Ok(ExitCode::SUCCESS);
    }
    outln!("scheme:   {} ({})", state.scheme, state.name);
    outln!("polarity: {}", state.polarity);
    outln!("system:   {}", state.system.as_str());
    let accent = state.accent.unwrap_or(manifest.appearance.accent);
    outln!("accent:   {accent}");
    if let Some(wallpaper) = &state.wallpaper {
        outln!("wallpaper: {wallpaper}");
    }
    if !state.fonts.is_empty() {
        let fonts: Vec<_> = state
            .fonts
            .iter()
            .map(|(role, name)| format!("{role}={name}"))
            .collect();
        outln!("fonts:    {}", fonts.join(", "));
    }
    let source = match (current.source, &manifest.pinned_state) {
        (Source::Preview, _) => format!(
            "preview at {} (`plywood pin` keeps it, `plywood reset` drops it)",
            manifest.preview_path().display()
        ),
        (Source::Pinned, Some(path)) => format!("pinned by this generation ({})", path.display()),
        _ => "declared appearance".to_string(),
    };
    outln!("source:   {source}");
    let repo = match ThemeState::load(&manifest.state_path) {
        Ok(Some(saved)) if saved == *state => "holds this state",
        Ok(Some(_)) => "holds another state",
        Ok(None) => "not written yet",
        Err(_) => "unreadable",
    };
    outln!("repo:     {} ({repo})", manifest.state_path.display());
    outln!("rendered: {}", manifest.rendered_dir().display());
    let names: Vec<_> = manifest.targets.iter().map(|t| t.name.as_str()).collect();
    outln!("targets:  {}", names.join(", "));
    Ok(ExitCode::SUCCESS)
}

/// One font per line; fonts on screen are followed by their roles.
fn list_fonts(manifest: &Manifest) -> Result<ExitCode> {
    let fonts = engine::current_state(manifest)?.state.fonts;
    for name in manifest.fonts.choices() {
        let roles: Vec<_> = fonts
            .iter()
            .filter(|(_, font)| *font == name)
            .map(|(role, _)| role.as_str())
            .collect();
        if roles.is_empty() {
            outln!("{name}");
        } else {
            outln!("{name}\t({})", roles.join(", "));
        }
    }
    Ok(ExitCode::SUCCESS)
}

fn list_targets(manifest: &Manifest) -> Result<ExitCode> {
    for target in manifest.targets()? {
        let template = match &target.template {
            TemplateSource::Builtin(_) => "built-in".to_string(),
            TemplateSource::File(path) => path.display().to_string(),
        };
        let reload = if target.reload.is_empty() {
            "-".to_string()
        } else {
            target.reload.join(" ")
        };
        outln!(
            "{}\t{}\t{template}\treload: {reload}",
            target.name,
            target.output.display()
        );
    }
    Ok(ExitCode::SUCCESS)
}

/// Logs to stderr. `RUST_LOG` overrides the default `warn` level.
fn init_tracing() {
    let filter = EnvFilter::builder()
        .with_default_directive(LevelFilter::WARN.into())
        .from_env_lossy();
    tracing_subscriber::fmt()
        .with_env_filter(filter)
        .with_writer(std::io::stderr)
        .init();
}

#[cfg(test)]
mod tests {
    use super::*;
    use clap::CommandFactory;

    #[test]
    fn cli_definition_is_valid() {
        Cli::command().debug_assert();
    }

    #[test]
    fn parses_every_layer() {
        for args in [
            &["apply", "gruvbox-dark-hard"][..],
            &["apply"],
            &["polarity", "toggle"],
            &["polarity", "set", "light"],
            &["font", "list"],
            &["font", "set", "sansSerif", "Inter"],
            &["font", "set", "sans-serif", "Inter"],
            &["accent", "set", "purple"],
            &["wallpaper", "set", "/tmp/wall.png"],
            &["wallpaper", "clear"],
            &["pin"],
            &["reset"],
            &["status", "--json"],
            &["scheme", "list"],
            &["target", "list"],
            &["daemon"],
            &["ipc", "send", "{}"],
            &["ipc", "subscribe"],
            &["--manifest", "m.json", "status"],
        ] {
            let argv = std::iter::once("plywood").chain(args.iter().copied());
            assert!(Cli::try_parse_from(argv).is_ok(), "{args:?}");
        }
        assert!(Cli::try_parse_from(["plywood", "polarity", "set", "ink"]).is_err());
        assert!(Cli::try_parse_from(["plywood", "accent", "set", "pink"]).is_err());
    }
}
