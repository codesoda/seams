use std::{path::PathBuf, process::Command};

use anyhow::{Context, Result, bail};
use tokio::sync::mpsc;

use crate::{
    config::{Paths, SoundConfig},
    model::{LifecycleStatus, ProjectChange},
};

const PLAYBACK_QUEUE: usize = 32;

#[derive(Debug, Clone)]
struct Playback {
    path: PathBuf,
    transition: String,
}

/// A bounded, serialized audio queue. Publishing never waits for playback and
/// sounds cannot overlap merely because events arrive in a burst.
#[derive(Clone, Default)]
pub struct SoundPlayer {
    config: SoundConfig,
    sender: Option<mpsc::Sender<Playback>>,
    paths: Option<Paths>,
}

impl SoundPlayer {
    pub fn new(config: SoundConfig, paths: Paths) -> Self {
        if !config.enabled {
            return Self::default();
        }
        let (sender, receiver) = mpsc::channel(PLAYBACK_QUEUE);
        tokio::spawn(playback_worker(receiver, paths.clone()));
        Self {
            config,
            sender: Some(sender),
            paths: Some(paths),
        }
    }

    pub fn notify(&self, change: &ProjectChange) {
        let Some(path) = sound_path(&self.config, change) else {
            return;
        };
        let Some(sender) = &self.sender else {
            return;
        };
        let playback = Playback {
            path: path.clone(),
            transition: transition_name(change),
        };
        if let Err(error) = sender.try_send(playback)
            && let Some(paths) = &self.paths
        {
            crate::daemon::log_line(
                paths,
                &format!(
                    "sound queue dropped transition {}: {error}",
                    transition_name(change)
                ),
            );
        }
    }
}

async fn playback_worker(mut receiver: mpsc::Receiver<Playback>, paths: Paths) {
    while let Some(playback) = receiver.recv().await {
        let description = playback.transition.clone();
        let result = tokio::task::spawn_blocking(move || play_file(playback.path)).await;
        match result {
            Ok(Ok(())) => {}
            Ok(Err(error)) => crate::daemon::log_line(
                &paths,
                &format!("sound playback failed for {description}: {error:#}"),
            ),
            Err(error) => crate::daemon::log_line(
                &paths,
                &format!("sound playback task failed for {description}: {error}"),
            ),
        }
    }
}

fn sound_path<'a>(config: &'a SoundConfig, change: &ProjectChange) -> Option<&'a PathBuf> {
    if !config.enabled || matches!(change, ProjectChange::Stale) {
        return None;
    }
    let transitions = &config.transitions;
    let selected = match change {
        ProjectChange::Stale => None,
        ProjectChange::NewProject { stage } => transitions
            .get("new-project")
            .or_else(|| transitions.get(stage)),
        ProjectChange::Stage { from, to } => transitions
            .get(&format!("{from}->{to}"))
            .or_else(|| transitions.get(to)),
        ProjectChange::Status { from, to } => transitions.get(&format!(
            "status:{}->{}",
            status_name(*from),
            status_name(*to)
        )),
        ProjectChange::Event { .. } => None,
    };
    selected
        .or_else(|| transitions.get("change"))
        .or(config.default.as_ref())
}

fn transition_name(change: &ProjectChange) -> String {
    match change {
        ProjectChange::Stale => "stale".into(),
        ProjectChange::NewProject { stage } => format!("new-project->{stage}"),
        ProjectChange::Stage { from, to } => format!("{from}->{to}"),
        ProjectChange::Status { from, to } => {
            format!("status:{}->{}", status_name(*from), status_name(*to))
        }
        ProjectChange::Event { stage } => format!("change:{stage}"),
    }
}

fn status_name(status: LifecycleStatus) -> &'static str {
    match status {
        LifecycleStatus::Active => "active",
        LifecycleStatus::Idle => "idle",
        LifecycleStatus::Cold => "cold",
        LifecycleStatus::Done => "done",
        LifecycleStatus::Evicted => "evicted",
    }
}

fn play_file(path: PathBuf) -> Result<()> {
    if !path.is_file() {
        bail!("sound file does not exist: {}", path.display());
    }
    let status = player_command(&path)?
        .status()
        .with_context(|| format!("start sound player for {}", path.display()))?;
    if !status.success() {
        bail!("sound player exited with {status} for {}", path.display());
    }
    Ok(())
}

#[cfg(target_os = "macos")]
fn player_command(path: &std::path::Path) -> Result<Command> {
    let mut command = Command::new("/usr/bin/afplay");
    command.arg(path);
    Ok(command)
}

#[cfg(target_os = "linux")]
fn player_command(path: &std::path::Path) -> Result<Command> {
    let mut command = Command::new("paplay");
    command.arg(path);
    Ok(command)
}

#[cfg(target_os = "windows")]
fn player_command(path: &std::path::Path) -> Result<Command> {
    let mut command = Command::new("powershell");
    command.args([
        "-NoProfile",
        "-NonInteractive",
        "-Command",
        "(New-Object Media.SoundPlayer $args[0]).PlaySync()",
    ]);
    command.arg(path);
    Ok(command)
}

#[cfg(not(any(target_os = "macos", target_os = "linux", target_os = "windows")))]
fn player_command(_path: &std::path::Path) -> Result<Command> {
    bail!("sound playback is not supported on this platform")
}

#[cfg(test)]
mod tests {
    use std::collections::BTreeMap;

    use super::*;

    fn configured() -> SoundConfig {
        SoundConfig {
            enabled: true,
            default: Some("default.wav".into()),
            transitions: BTreeMap::from([
                ("change".into(), "change.wav".into()),
                ("plan-review".into(), "review-stage.wav".into()),
                ("planning->plan-review".into(), "exact-review.wav".into()),
                ("new-project".into(), "new.wav".into()),
                ("status:active->done".into(), "done.wav".into()),
            ]),
        }
    }

    #[test]
    fn exact_transition_precedes_destination_and_fallbacks() {
        let config = configured();
        assert_eq!(
            sound_path(
                &config,
                &ProjectChange::Stage {
                    from: "planning".into(),
                    to: "plan-review".into()
                }
            ),
            Some(&PathBuf::from("exact-review.wav"))
        );
        assert_eq!(
            sound_path(
                &config,
                &ProjectChange::Stage {
                    from: "implementing".into(),
                    to: "plan-review".into()
                }
            ),
            Some(&PathBuf::from("review-stage.wav"))
        );
    }

    #[test]
    fn special_and_change_keys_are_selected() {
        let config = configured();
        assert_eq!(
            sound_path(
                &config,
                &ProjectChange::NewProject {
                    stage: "scoping".into()
                }
            ),
            Some(&PathBuf::from("new.wav"))
        );
        assert_eq!(
            sound_path(
                &config,
                &ProjectChange::Status {
                    from: LifecycleStatus::Active,
                    to: LifecycleStatus::Done
                }
            ),
            Some(&PathBuf::from("done.wav"))
        );
        assert_eq!(
            sound_path(
                &config,
                &ProjectChange::Event {
                    stage: "verifying".into()
                }
            ),
            Some(&PathBuf::from("change.wav"))
        );
    }

    #[test]
    fn stale_and_disabled_configs_are_silent() {
        let config = configured();
        assert_eq!(sound_path(&config, &ProjectChange::Stale), None);
        let mut disabled = config;
        disabled.enabled = false;
        assert_eq!(
            sound_path(
                &disabled,
                &ProjectChange::Event {
                    stage: "planning".into()
                }
            ),
            None
        );
    }
}
