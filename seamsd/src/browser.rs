use std::process::{Command, Stdio};

use anyhow::{Context, Result};

pub fn ui_url(port: u16) -> String {
    format!("http://127.0.0.1:{port}")
}

/// Ask the host desktop to open the daemon UI. The command and argument shape
/// are fixed per platform; the loopback URL is never interpreted by a shell.
pub fn open_ui(port: u16) -> Result<()> {
    let url = ui_url(port);
    let mut command = opener(&url)?;
    command
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
        .with_context(|| format!("open web UI at {url}"))?;
    Ok(())
}

#[cfg(target_os = "macos")]
fn opener(url: &str) -> Result<Command> {
    let mut command = Command::new("open");
    command.arg(url);
    Ok(command)
}

#[cfg(target_os = "linux")]
fn opener(url: &str) -> Result<Command> {
    let mut command = Command::new("xdg-open");
    command.arg(url);
    Ok(command)
}

#[cfg(target_os = "windows")]
fn opener(url: &str) -> Result<Command> {
    let mut command = Command::new("cmd");
    command.args(["/C", "start", "", url]);
    Ok(command)
}

#[cfg(not(any(target_os = "macos", target_os = "linux", target_os = "windows")))]
fn opener(_url: &str) -> Result<Command> {
    anyhow::bail!("opening a browser is not supported on this platform")
}

#[cfg(test)]
mod tests {
    use super::ui_url;

    #[test]
    fn formats_loopback_ui_url() {
        assert_eq!(ui_url(43127), "http://127.0.0.1:43127");
    }
}
