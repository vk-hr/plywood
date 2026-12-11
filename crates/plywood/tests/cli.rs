use std::fs;
use std::io::{BufRead, BufReader, Read};
use std::path::{Path, PathBuf};
use std::process::{Command, Output};
use std::time::{Duration, Instant};

const DARK: &str = r##"system: "base16"
name: "Test Dark"
author: "plywood"
variant: "dark"
palette:
  base00: "#1d2021"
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

/// A temp workspace with two schemes and a manifest for all built-ins.
struct Fixture {
    dir: PathBuf,
}

impl Fixture {
    fn new(name: &str) -> Self {
        let dir = std::env::temp_dir().join(format!("plywood-cli-{}-{name}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(dir.join("schemes")).unwrap();
        fs::create_dir_all(dir.join("config-repo/plywood")).unwrap();
        fs::write(dir.join("schemes/test-dark.yaml"), DARK).unwrap();
        let light = DARK
            .replace("Test Dark", "Test Light")
            .replace("\"dark\"", "\"light\"")
            .replace("#1d2021", "#f9f5d7");
        fs::write(dir.join("schemes/test-light.yaml"), light).unwrap();
        let fx = Self { dir };
        fx.write_manifest("", "");
        fx
    }

    /// Writes the manifest, with `fields` (each ending in a comma) added at
    /// the top and `targets` (each starting with a comma) after the
    /// built-ins.
    fn write_manifest(&self, fields: &str, targets: &str) {
        let manifest = format!(
            r#"{{
              "version": 1, {fields}
              "statePath": "config-repo/plywood/theme-state.json",
              "previewPath": "state/preview.json",
              "renderedDir": "rendered",
              "schemeDirs": ["schemes"],
              "appearance": {{ "polarity": "dark", "dark": "test-dark", "light": "test-light" }},
              "targets": [
                {{ "name": "kitty", "reload": ["touch", "{}"] }},
                {{ "name": "btop", "reload": [] }},
                {{ "name": "palette-json" }} {targets}
              ]
            }}"#,
            self.dir.join("reloaded").display()
        );
        fs::write(self.dir.join("manifest.json"), manifest).unwrap();
    }

    /// Adds top-level manifest fields, e.g. `"autoPin": true`.
    fn manifest_fields(&self, fields: &str) {
        let path = self.dir.join("manifest.json");
        let json = fs::read_to_string(&path).unwrap().replacen(
            "\"version\": 1,",
            &format!("\"version\": 1, {fields},"),
            1,
        );
        fs::write(path, json).unwrap();
    }

    fn exists(&self, path: &str) -> bool {
        self.dir.join(path).exists()
    }

    fn run(&self, args: &[&str]) -> Output {
        Command::new(env!("CARGO_BIN_EXE_plywood"))
            .arg("--manifest")
            .arg(self.dir.join("manifest.json"))
            .args(args)
            // A missing socket, so a daemon on this machine cannot catch the test.
            .env("PLYWOOD_SOCKET", self.dir.join("no-daemon.sock"))
            .output()
            .expect("run plywood")
    }

    fn ok(&self, args: &[&str]) -> String {
        let out = self.run(args);
        assert!(
            out.status.success(),
            "{args:?} failed: {}",
            String::from_utf8_lossy(&out.stderr)
        );
        String::from_utf8(out.stdout).unwrap()
    }

    fn read(&self, path: &str) -> String {
        fs::read_to_string(self.dir.join(path)).unwrap()
    }
}

fn line_reader(reader: impl Read + Send + 'static) -> std::sync::mpsc::Receiver<String> {
    let (tx, rx) = std::sync::mpsc::channel();
    std::thread::spawn(move || {
        let mut reader = BufReader::new(reader);
        loop {
            let mut line = String::new();
            match reader.read_line(&mut line) {
                Ok(0) | Err(_) => break,
                Ok(_) => {
                    if tx.send(line).is_err() {
                        break;
                    }
                }
            }
        }
    });
    rx
}

fn wait_for(path: &Path) -> bool {
    let deadline = Instant::now() + Duration::from_secs(5);
    while Instant::now() < deadline {
        if path.exists() {
            return true;
        }
        std::thread::sleep(Duration::from_millis(20));
    }
    false
}

#[test]
fn version_flag_prints_version() {
    let out = Command::new(env!("CARGO_BIN_EXE_plywood"))
        .arg("--version")
        .output()
        .unwrap();
    assert!(out.status.success());
    let stdout = String::from_utf8_lossy(&out.stdout);
    assert_eq!(
        stdout.trim(),
        format!("plywood {}", env!("CARGO_PKG_VERSION"))
    );
}

const PREVIEW: &str = "state/preview.json";
const REPO_STATE: &str = "config-repo/plywood/theme-state.json";

#[test]
fn apply_renders_declared_appearance_without_writing_state() {
    let fx = Fixture::new("apply");
    let status = fx.ok(&["status"]);
    assert!(status.contains("source:   declared appearance"), "{status}");
    assert!(status.contains("(not written yet)"), "{status}");

    let out = fx.ok(&["apply"]);
    assert!(
        out.contains("applied test-dark (dark, declared): updated 3/3"),
        "{out}"
    );
    assert!(
        fx.read("rendered/kitty.conf")
            .contains("background #1d2021")
    );
    assert!(
        fx.read("rendered/btop.theme")
            .contains(r##"theme[main_bg]="#1d2021""##)
    );
    assert!(
        fx.read("rendered/palette.json")
            .contains(r##""base0A": "#fabd2f""##)
    );
    assert!(
        wait_for(&fx.dir.join("reloaded")),
        "kitty reload did not run"
    );
    assert!(!fx.exists(PREVIEW));
    assert!(!fx.exists(REPO_STATE));

    // Unchanged output is not rewritten or reloaded.
    let out = fx.ok(&["apply"]);
    assert!(
        out.contains("updated 0/3 targets, started 0 reloads"),
        "{out}"
    );
}

#[test]
fn preview_pin_and_reset() {
    let fx = Fixture::new("preview");
    let out = fx.ok(&["polarity", "toggle"]);
    assert!(out.contains("test-light (light, preview)"), "{out}");
    assert!(
        fx.read("rendered/kitty.conf")
            .contains("background #f9f5d7")
    );
    assert!(fx.read(PREVIEW).contains(r#""polarity": "light""#));
    assert!(!fx.exists(REPO_STATE));
    let status = fx.ok(&["status"]);
    assert!(status.contains("source:   preview"), "{status}");

    let out = fx.ok(&["pin"]);
    assert!(out.contains("pinned test-light"), "{out}");
    assert!(fx.read(REPO_STATE).contains(r#""base00": "f9f5d7""#));
    assert!(fx.ok(&["pin"]).contains("already holds test-light"));
    assert!(fx.ok(&["status"]).contains("(holds this state)"));

    let out = fx.ok(&["reset"]);
    assert!(out.contains("test-dark (dark, declared)"), "{out}");
    assert!(!fx.exists(PREVIEW));
    assert!(
        fx.read("rendered/kitty.conf")
            .contains("background #1d2021")
    );
    // The pin stays until a rebuild picks it up.
    assert!(fx.read(REPO_STATE).contains("test-light"));
    assert!(fx.ok(&["status"]).contains("(holds another state)"));
}

#[test]
fn returning_to_pinned_state_drops_preview() {
    let fx = Fixture::new("return");
    fx.ok(&["apply", "test-light"]);
    assert!(fx.exists(PREVIEW));
    let out = fx.ok(&["apply", "test-dark"]);
    assert!(out.contains("(dark, declared)"), "{out}");
    assert!(!fx.exists(PREVIEW));
}

#[test]
fn generation_pinned_state_wins_over_appearance() {
    let fx = Fixture::new("pinned");
    fx.ok(&["apply", "test-light"]);
    fx.ok(&["pin"]);
    fs::copy(fx.dir.join(REPO_STATE), fx.dir.join("pinned.json")).unwrap();
    fx.manifest_fields(r#""pinnedState": "pinned.json""#);

    // The preview now matches the pinned state, so re-applying drops it.
    let out = fx.ok(&["apply"]);
    assert!(out.contains("test-light (light, pinned)"), "{out}");
    assert!(!fx.exists(PREVIEW));

    fx.ok(&["polarity", "toggle"]);
    assert!(fx.ok(&["status"]).contains("scheme:   test-dark"));
    fx.ok(&["reset"]);
    let status = fx.ok(&["status"]);
    assert!(status.contains("scheme:   test-light"), "{status}");
    assert!(status.contains("pinned by this generation"), "{status}");
}

#[test]
fn auto_pin_writes_repo_state_on_every_apply() {
    let fx = Fixture::new("auto-pin");
    fx.manifest_fields(r#""autoPin": true"#);
    fx.ok(&["apply", "test-light"]);
    assert!(fx.read(REPO_STATE).contains("test-light"));
    fx.ok(&["reset"]);
    assert!(fx.read(REPO_STATE).contains("test-dark"));
}

#[test]
fn lists_schemes_and_targets() {
    let fx = Fixture::new("list");
    assert_eq!(fx.ok(&["scheme", "list"]), "test-dark\ntest-light\n");
    let targets = fx.ok(&["target", "list"]);
    assert!(targets.contains("kitty.conf"), "{targets}");
    assert!(targets.contains("reload: touch"), "{targets}");
    assert!(targets.contains("btop\t"), "{targets}");
}

#[test]
fn closed_stdout_exits_quietly() {
    let fx = Fixture::new("pipe");
    let (reader, writer) = std::io::pipe().unwrap();
    drop(reader);
    let out = Command::new(env!("CARGO_BIN_EXE_plywood"))
        .arg("--manifest")
        .arg(fx.dir.join("manifest.json"))
        .args(["scheme", "list"])
        .stdout(writer)
        .output()
        .unwrap();
    assert!(out.status.success(), "{out:?}");
    assert!(
        out.stderr.is_empty(),
        "{}",
        String::from_utf8_lossy(&out.stderr)
    );
}

/// A fixture with declared fonts and font targets. The GTK reload is a
/// custom one, so it runs as written: `{{...}}` stays literal.
fn font_fixture(name: &str) -> Fixture {
    let fx = Fixture::new(name);
    fx.write_manifest(
        r#""fonts": { "monospace": "Mono A", "sansSerif": "Sans A",
                      "candidates": ["Mono B"], "sizes": { "applications": 11 } },"#,
        &format!(
            r#", {{ "name": "kitty-font" }},
                {{ "name": "gtk-font", "reload": ["touch", "{}/gtk {{{{font-sans-serif}}}}"] }}"#,
            fx.dir.display()
        ),
    );
    fx
}

#[test]
fn font_preview_pin_and_reset() {
    let fx = font_fixture("fonts");
    let status = fx.ok(&["status"]);
    assert!(
        status.contains("fonts:    monospace=Mono A, sansSerif=Sans A"),
        "{status}"
    );
    fx.ok(&["apply"]);
    assert!(
        fx.read("rendered/kitty-font.conf")
            .contains("font_family Mono A")
    );
    assert_eq!(fx.read("rendered/gtk-font.txt"), "Sans A 11\n");
    assert!(
        wait_for(&fx.dir.join("gtk {{font-sans-serif}}")),
        "gtk reload did not run as written"
    );
    assert_eq!(
        fx.ok(&["font", "list"]),
        "Mono A\t(monospace)\nSans A\t(sansSerif)\nMono B\n"
    );

    let out = fx.ok(&["font", "set", "monospace", "Mono B"]);
    assert!(
        out.starts_with("applied monospace font Mono B (preview): updated 1/5 targets"),
        "{out}"
    );
    assert!(
        fx.read("rendered/kitty-font.conf")
            .contains("font_family Mono B")
    );
    assert!(fx.read(PREVIEW).contains(r#""monospace": "Mono B""#));

    // A scheme change keeps the previewed font.
    fx.ok(&["apply", "test-light"]);
    assert!(fx.read(PREVIEW).contains(r#""monospace": "Mono B""#));
    assert!(fx.read("rendered/kitty-font.conf").contains("Mono B"));

    fx.ok(&["pin"]);
    assert!(fx.read(REPO_STATE).contains(r#""monospace": "Mono B""#));
    fx.ok(&["reset"]);
    assert!(
        fx.read("rendered/kitty-font.conf")
            .contains("font_family Mono A")
    );
    assert!(!fx.exists(PREVIEW));
}

#[test]
fn font_set_rejects_unknown_fonts_and_undeclared_roles() {
    let fx = font_fixture("font-errors");
    let out = fx.run(&["font", "set", "monospace", "Nope"]);
    assert!(!out.status.success());
    assert!(String::from_utf8_lossy(&out.stderr).contains("`Nope` is not a candidate"));
    let out = fx.run(&["font", "set", "serif", "Mono B"]);
    assert!(!out.status.success());
    assert!(String::from_utf8_lossy(&out.stderr).contains("no serif font is declared"));
    assert!(!fx.exists(PREVIEW));
}

#[test]
fn accent_preview_survives_scheme_changes_and_follows_remaps() {
    let fx = Fixture::new("accent");
    fx.manifest_fields(
        r#""semantic": { "roles": { "border": "base02" }, "hues": { "purple": "base0F" } }"#,
    );
    fx.ok(&["apply"]);
    assert!(
        fx.read("rendered/kitty.conf")
            .contains("active_border_color #504945")
    );
    assert!(
        fx.read("rendered/btop.theme")
            .contains(r##"theme[hi_fg]="#83a598""##)
    );

    let out = fx.ok(&["accent", "set", "purple"]);
    assert!(out.starts_with("applied accent purple (preview)"), "{out}");
    // `purple` is remapped to base0F.
    assert!(
        fx.read("rendered/btop.theme")
            .contains(r##"theme[hi_fg]="#d65d0e""##)
    );
    fx.ok(&["apply", "test-light"]);
    assert!(fx.ok(&["status"]).contains("accent:   purple"));
    fx.ok(&["pin"]);
    assert!(fx.read(REPO_STATE).contains(r#""accent": "purple""#));
    fx.ok(&["reset"]);
    assert!(fx.ok(&["status"]).contains("accent:   blue"));
    assert!(!fx.exists(PREVIEW));
}

#[test]
fn unknown_scheme_fails_without_writing_state() {
    let fx = Fixture::new("unknown");
    let out = fx.run(&["apply", "nope"]);
    assert!(!out.status.success());
    assert!(String::from_utf8_lossy(&out.stderr).contains("scheme `nope` not found"));
    assert!(!fx.exists(PREVIEW));
    assert!(!fx.exists("rendered/kitty.conf"));
}

#[test]
fn set_same_polarity_keeps_runtime_scheme() {
    let fx = Fixture::new("set-same");
    let custom = fx.dir.join("custom-dark.yaml");
    fs::write(&custom, DARK.replace("#1d2021", "#000000")).unwrap();
    fx.ok(&["apply", custom.to_str().unwrap()]);
    fx.ok(&["polarity", "set", "dark"]);
    assert!(fx.ok(&["status"]).contains("scheme:   custom-dark"));
    assert!(
        fx.read("rendered/kitty.conf")
            .contains("background #000000")
    );
}

#[test]
fn broken_preview_blocks_only_reapply() {
    let fx = Fixture::new("broken-preview");
    let preview = fx.dir.join(PREVIEW);
    fs::create_dir_all(preview.parent().unwrap()).unwrap();
    fs::write(&preview, r#"{ "version": 1, "polarity": "ink" }"#).unwrap();
    assert!(!fx.run(&["apply"]).status.success());
    fx.ok(&["apply", "test-light"]);
    assert!(fx.read(PREVIEW).contains("test-light"));

    fs::write(&preview, "garbage").unwrap();
    fx.ok(&["reset"]);
    assert!(!fx.exists(PREVIEW));
}

#[test]
fn missing_repo_folder_fails_pin_and_auto_pin() {
    let fx = Fixture::new("missing-repo");
    fs::remove_dir_all(fx.dir.join("config-repo")).unwrap();
    // Previews do not need the repo.
    fx.ok(&["apply", "test-light"]);
    let out = fx.run(&["pin"]);
    assert!(!out.status.success());
    assert!(String::from_utf8_lossy(&out.stderr).contains("does not exist"));
    assert!(!fx.exists("config-repo"));

    // With autoPin, the apply fails before any rendered file changes.
    fx.manifest_fields(r#""autoPin": true"#);
    let out = fx.run(&["apply", "test-dark"]);
    assert!(!out.status.success());
    assert!(!fx.exists("config-repo"));
    assert!(
        fx.read("rendered/kitty.conf")
            .contains("background #f9f5d7")
    );
}

#[test]
fn wallpaper_is_stored_and_kept_across_schemes() {
    let fx = Fixture::new("wallpaper");
    let missing = fx.run(&["wallpaper", "set", "relative.png"]);
    assert!(
        !missing.status.success(),
        "a missing relative path must fail"
    );

    let wall = fx.dir.join("wall.png");
    fs::write(&wall, b"png").unwrap();
    let out = fx.ok(&["wallpaper", "set", wall.to_str().unwrap()]);
    assert!(out.contains("wallpaper"), "{out}");
    assert!(
        fx.read("state/preview.json")
            .contains(&wall.display().to_string())
    );

    fx.ok(&["apply", "test-light"]);
    assert!(
        fx.read("state/preview.json")
            .contains(&wall.display().to_string()),
        "a scheme change keeps the wallpaper"
    );
    fx.ok(&["wallpaper", "clear"]);
    let preview = fx.read("state/preview.json");
    assert!(preview.contains("\"wallpaper\": null"), "{preview}");
}

#[test]
fn daemon_applies_and_notifies() {
    let fx = Fixture::new("daemon");
    let socket = fx.dir.join("daemon.sock");
    let mut daemon = Command::new(env!("CARGO_BIN_EXE_plywood"))
        .arg("--manifest")
        .arg(fx.dir.join("manifest.json"))
        .arg("daemon")
        .env("PLYWOOD_SOCKET", &socket)
        .stdout(std::process::Stdio::null())
        .stderr(std::process::Stdio::null())
        .spawn()
        .expect("spawn daemon");

    let up = wait_for(&socket);
    assert!(up, "daemon socket did not appear");

    let mut sub = Command::new(env!("CARGO_BIN_EXE_plywood"))
        .arg("--manifest")
        .arg(fx.dir.join("manifest.json"))
        .args(["ipc", "subscribe"])
        .env("PLYWOOD_SOCKET", &socket)
        .stdout(std::process::Stdio::piped())
        .stderr(std::process::Stdio::null())
        .spawn()
        .expect("spawn subscribe");
    let lines = line_reader(sub.stdout.take().unwrap());
    let ack = lines
        .recv_timeout(Duration::from_secs(5))
        .unwrap_or_else(|_| "timed out".into());
    assert!(ack.contains("subscribed"), "{ack}");

    let out = Command::new(env!("CARGO_BIN_EXE_plywood"))
        .arg("--manifest")
        .arg(fx.dir.join("manifest.json"))
        .args(["apply", "test-light"])
        .env("PLYWOOD_SOCKET", &socket)
        .output()
        .expect("apply through daemon");
    assert!(
        out.status.success(),
        "{}",
        String::from_utf8_lossy(&out.stderr)
    );
    let event = lines
        .recv_timeout(Duration::from_secs(5))
        .unwrap_or_else(|_| "timed out".into());
    assert!(event.contains("\"event\":\"changed\""), "{event}");
    assert!(event.contains("test-light"), "{event}");
    assert!(
        fx.read("rendered/kitty.conf")
            .contains("background #f9f5d7")
    );

    let _ = Command::new(env!("CARGO_BIN_EXE_plywood"))
        .args(["ipc", "send", "{\"method\":\"shutdown\"}"])
        .env("PLYWOOD_SOCKET", &socket)
        .output();
    let _ = daemon.wait();
    let _ = sub.wait();
}
