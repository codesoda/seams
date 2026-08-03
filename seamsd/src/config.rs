use std::{
    collections::BTreeMap,
    env, fs,
    path::{Path, PathBuf},
    time::Duration,
};

use anyhow::{Context, Result};
use serde::{Deserialize, Serialize};

pub const DEFAULT_EVENTS_MAX_MB: u64 = 20;
pub const DEFAULT_SNAPSHOT_DEBOUNCE_MS: u64 = 2_000;
pub const DEFAULT_CONFIG_TEMPLATE: &str = include_str!("../config.example.toml");

#[derive(Debug, Clone)]
pub struct Paths {
    pub root: PathBuf,
    pub lock: PathBuf,
    pub pid: PathBuf,
    pub port: PathBuf,
    pub state: PathBuf,
    pub events: PathBuf,
    pub outbox: PathBuf,
    pub outbox_lock: PathBuf,
    pub log: PathBuf,
    pub config: PathBuf,
}

impl Paths {
    pub fn discover() -> Result<Self> {
        let root = if let Some(path) = env::var_os("SEAMSD_HOME") {
            PathBuf::from(path)
        } else {
            let home = env::var_os("HOME").context("HOME is not set")?;
            PathBuf::from(home).join(".seams/daemon")
        };
        Ok(Self::from_root(root))
    }

    pub fn from_root(root: PathBuf) -> Self {
        Self {
            lock: root.join("seamsd.lock"),
            pid: root.join("seamsd.pid"),
            port: root.join("seamsd.port"),
            state: root.join("state.json"),
            events: root.join("events.jsonl"),
            outbox: root.join("outbox.jsonl"),
            outbox_lock: root.join("outbox.lock"),
            log: root.join("seamsd.log"),
            config: root.join("config.toml"),
            root,
        }
    }

    pub fn ensure(&self) -> Result<()> {
        fs::create_dir_all(&self.root)
            .with_context(|| format!("create daemon directory {}", self.root.display()))?;
        #[cfg(unix)]
        {
            use std::os::unix::fs::PermissionsExt;
            fs::set_permissions(&self.root, fs::Permissions::from_mode(0o700))
                .with_context(|| format!("secure daemon directory {}", self.root.display()))?;
        }
        Ok(())
    }
}

#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq, Eq)]
pub struct Config {
    #[serde(default)]
    pub retention: RetentionConfig,
    #[serde(default)]
    pub sound: SoundConfig,
}

impl Config {
    pub fn load(paths: &Paths) -> Result<Self> {
        paths.ensure()?;
        let contents = match fs::read_to_string(&paths.config) {
            Ok(contents) => contents,
            Err(error) if error.kind() == std::io::ErrorKind::NotFound => {
                fs::write(&paths.config, DEFAULT_CONFIG_TEMPLATE)
                    .with_context(|| format!("write {}", paths.config.display()))?;
                DEFAULT_CONFIG_TEMPLATE.to_owned()
            }
            Err(error) => {
                return Err(error).with_context(|| format!("read {}", paths.config.display()));
            }
        };
        let mut config: Self = toml::from_str(&contents)
            .with_context(|| format!("parse {}", paths.config.display()))?;
        config.sound.resolve_paths(&paths.root);
        Ok(config)
    }
}

#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq, Eq)]
#[serde(default)]
pub struct SoundConfig {
    pub enabled: bool,
    pub default: Option<PathBuf>,
    pub transitions: BTreeMap<String, PathBuf>,
}

impl SoundConfig {
    fn resolve_paths(&mut self, base: &Path) {
        if let Some(path) = self.default.as_mut() {
            *path = resolve_path(path, base);
        }
        for path in self.transitions.values_mut() {
            *path = resolve_path(path, base);
        }
    }
}

fn resolve_path(path: &Path, base: &Path) -> PathBuf {
    if path.is_absolute() {
        path.to_owned()
    } else {
        base.join(path)
    }
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
#[serde(default)]
pub struct RetentionConfig {
    pub active_secs: u64,
    pub idle_hours: u64,
    pub cold_days: u64,
    pub evict_days: u64,
    pub events_max_mb: u64,
    pub snapshot_debounce_ms: u64,
}

impl Default for RetentionConfig {
    fn default() -> Self {
        Self {
            active_secs: 1_800,
            idle_hours: 4,
            cold_days: 2,
            evict_days: 14,
            events_max_mb: DEFAULT_EVENTS_MAX_MB,
            snapshot_debounce_ms: DEFAULT_SNAPSHOT_DEBOUNCE_MS,
        }
    }
}

impl RetentionConfig {
    pub fn active_window(&self) -> Duration {
        Duration::from_secs(self.active_secs)
    }

    pub fn idle_after(&self) -> Duration {
        Duration::from_secs(self.idle_hours.saturating_mul(60 * 60))
    }

    pub fn cold_after(&self) -> Duration {
        Duration::from_secs(self.cold_days.saturating_mul(24 * 60 * 60))
    }

    pub fn evict_after(&self) -> Duration {
        Duration::from_secs(self.evict_days.saturating_mul(24 * 60 * 60))
    }

    pub fn events_max_bytes(&self) -> u64 {
        self.events_max_mb.saturating_mul(1024 * 1024)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn partial_config_uses_defaults() {
        let config: Config = toml::from_str("[retention]\nactive_secs = 7\n").unwrap();
        assert_eq!(config.retention.active_secs, 7);
        assert_eq!(config.retention.cold_days, 2);
        assert!(!config.sound.enabled);
    }

    #[test]
    fn missing_config_creates_the_documented_disabled_template() {
        let directory = tempfile::tempdir().unwrap();
        let paths = Paths::from_root(directory.path().join("daemon"));
        let config = Config::load(&paths).unwrap();
        assert!(!config.sound.enabled);
        let contents = fs::read_to_string(&paths.config).unwrap();
        assert!(contents.contains("[sound.transitions]"));
        assert!(contents.contains("planning->plan-review"));
        assert!(contents.contains("ci-watching"));
    }

    #[test]
    fn sound_paths_are_resolved_from_the_daemon_directory() {
        let directory = tempfile::tempdir().unwrap();
        let paths = Paths::from_root(directory.path().join("daemon"));
        paths.ensure().unwrap();
        fs::write(
            &paths.config,
            "[sound]\nenabled = true\ndefault = \"sounds/change.wav\"\n\
             [sound.transitions]\n\"planning->plan-review\" = \"review.wav\"\n",
        )
        .unwrap();
        let config = Config::load(&paths).unwrap();
        assert_eq!(
            config.sound.default,
            Some(paths.root.join("sounds/change.wav"))
        );
        assert_eq!(
            config.sound.transitions["planning->plan-review"],
            paths.root.join("review.wav")
        );
    }

    #[cfg(unix)]
    #[test]
    fn runtime_directory_is_private() {
        use std::os::unix::fs::PermissionsExt;

        let directory = tempfile::tempdir().unwrap();
        let paths = Paths::from_root(directory.path().join("daemon"));
        paths.ensure().unwrap();
        let mode = fs::metadata(&paths.root).unwrap().permissions().mode() & 0o777;
        assert_eq!(mode, 0o700);
    }
}
