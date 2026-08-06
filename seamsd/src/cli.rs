use std::{
    fs::{self, OpenOptions},
    io::{Read, Seek, SeekFrom, Write},
    net::{IpAddr, Ipv4Addr, SocketAddr, TcpStream},
    path::PathBuf,
    process::{Command, Stdio},
    time::{Duration, Instant},
};

use anyhow::{Context, Result, anyhow, bail};
use clap::{Args, Parser, Subcommand};
use serde_json::Value;

use crate::{
    api::StatusResponse,
    config::Paths,
    daemon,
    model::{PublishEvent, Registry},
    persistence,
};

const PUBLISH_TIMEOUT: Duration = Duration::from_millis(150);
const STATUS_TIMEOUT: Duration = Duration::from_millis(500);

#[derive(Debug, Parser)]
#[command(name = "seamsd", version, about)]
pub struct Cli {
    #[command(subcommand)]
    command: Commands,
}

#[derive(Debug, Subcommand)]
enum Commands {
    /// Ensure the daemon is running.
    Start {
        /// Run attached to this terminal.
        #[arg(long)]
        foreground: bool,
        /// Listening port; 0 asks the OS for a free port.
        #[arg(long)]
        port: Option<u16>,
        /// Do not open the web UI in the default browser.
        #[arg(long)]
        no_open: bool,
    },
    /// Open the web UI of the running daemon in the default browser.
    Open {
        /// Print the URL instead of opening a browser.
        #[arg(long)]
        print: bool,
        /// Fail instead of starting a stopped daemon.
        #[arg(long)]
        no_start: bool,
    },
    /// Stop the running daemon.
    Stop,
    /// Show daemon discovery and health information.
    Status,
    /// Best-effort event publish. An absent daemon is not an error.
    Publish(Box<PublishArgs>),
    /// Print the daemon log.
    Logs {
        #[arg(short = 'f', long)]
        follow: bool,
    },
}

#[derive(Debug, Args)]
struct PublishArgs {
    #[arg(long)]
    project: PathBuf,
    #[arg(long)]
    event: String,
    #[arg(long)]
    main_root: Option<PathBuf>,
    #[arg(long)]
    project_name: Option<String>,
    /// Master-plan title: what this session is for. Lane metadata, not detail.
    #[arg(long)]
    plan_title: Option<String>,
    #[arg(long)]
    seams_version: Option<String>,
    #[arg(long)]
    command: Option<String>,
    #[arg(long)]
    agent: Option<String>,
    #[arg(long)]
    seam: Option<String>,
    #[arg(long, value_name = "DETAIL")]
    json: Option<String>,
}

pub async fn run() -> Result<u8> {
    let cli = Cli::parse();
    let paths = Paths::discover()?;
    match cli.command {
        Commands::Start {
            foreground,
            port,
            no_open,
        } => {
            start(paths, foreground, port.unwrap_or(0), !no_open).await?;
            Ok(0)
        }
        Commands::Open { print, no_start } => open(paths, print, no_start).await,
        Commands::Stop => {
            stop(&paths).await?;
            Ok(0)
        }
        Commands::Status => status(&paths),
        Commands::Publish(arguments) => {
            let PublishArgs {
                project,
                event,
                main_root,
                project_name,
                plan_title,
                seams_version,
                command,
                agent,
                seam,
                json,
            } = *arguments;
            let detail = json.map_or_else(
                || Ok(Value::Object(serde_json::Map::new())),
                |value| serde_json::from_str::<Value>(&value).context("parse --json detail"),
            )?;
            if !detail.is_object() {
                bail!("--json detail must be a JSON object");
            }
            // Command-log details carry the invocation timestamp. Preserve it
            // at the protocol level so a delayed background publisher cannot
            // regress or reopen newer terminal state.
            let published_at = detail
                .get("ts")
                .and_then(Value::as_str)
                .and_then(|value| chrono::DateTime::parse_from_rfc3339(value).ok())
                .map(|value| value.with_timezone(&chrono::Utc))
                .unwrap_or_else(chrono::Utc::now);
            let publish = PublishEvent {
                project_root: project.to_string_lossy().into_owned(),
                main_root: main_root.map(|path| path.to_string_lossy().into_owned()),
                project_name,
                plan_title,
                seams_version,
                ts: Some(published_at),
                kind: event,
                command,
                agent,
                seam,
                detail,
            };
            publish_best_effort(&paths, &publish);
            Ok(0)
        }
        Commands::Logs { follow } => {
            logs(&paths, follow).await?;
            Ok(0)
        }
    }
}

async fn start(paths: Paths, foreground: bool, port: u16, open_ui: bool) -> Result<()> {
    paths.ensure()?;
    if daemon::is_running(&paths)? {
        return Ok(());
    }
    daemon::cleanup_discovery(&paths);
    if foreground {
        return daemon::run_foreground(paths, port, open_ui).await;
    }

    let executable = std::env::current_exe().context("locate seamsd executable")?;
    let stdout = OpenOptions::new()
        .create(true)
        .append(true)
        .open(&paths.log)?;
    let stderr = stdout.try_clone()?;
    let mut command = Command::new(executable);
    command
        .arg("start")
        .arg("--foreground")
        .arg("--port")
        .arg(port.to_string())
        .arg("--no-open")
        .stdin(Stdio::null())
        .stdout(Stdio::from(stdout))
        .stderr(Stdio::from(stderr));
    detach(&mut command);
    let mut child = command.spawn().context("spawn foreground daemon child")?;

    let deadline = Instant::now() + Duration::from_secs(5);
    loop {
        let child_status = child.try_wait()?;
        if daemon::is_running(&paths)?
            && let Ok(port) = read_port(&paths)
            && http_request(port, "GET", "/api/status", None, STATUS_TIMEOUT).is_ok()
        {
            if open_ui {
                open_ui_best_effort(&paths, port);
            }
            return Ok(());
        }
        if let Some(status) = child_status
            && !status.success()
        {
            bail!("daemon child exited during startup with {status}");
        }
        if Instant::now() >= deadline {
            let _ = child.kill();
            bail!("timed out waiting for daemon startup");
        }
        tokio::time::sleep(Duration::from_millis(25)).await;
    }
}

/// Show the board of an already-running daemon. Unlike `start`, this is an
/// explicit user request, so a failed browser launch is a real error rather
/// than a best-effort warning.
async fn open(paths: Paths, print_only: bool, no_start: bool) -> Result<u8> {
    if !daemon::is_running(&paths)? {
        if no_start {
            println!("stopped");
            return Ok(1);
        }
        // Let this command own the browser launch so success and failure are
        // reported the same way whether or not a start was needed.
        start(paths.clone(), false, 0, false).await?;
    }
    let port = read_port(&paths)?;
    if print_only {
        println!("{}", crate::browser::ui_url(port));
    } else {
        crate::browser::open_ui(port)?;
    }
    Ok(0)
}

fn open_ui_best_effort(paths: &Paths, port: u16) {
    if let Err(error) = crate::browser::open_ui(port) {
        let message = format!(
            "could not open web UI at {}: {error:#}",
            crate::browser::ui_url(port)
        );
        daemon::log_line(paths, &message);
        eprintln!("seamsd: warning: {message}");
    }
}

#[cfg(unix)]
fn detach(command: &mut Command) {
    use std::os::unix::process::CommandExt;

    // SAFETY: `setsid` is async-signal-safe and the closure performs no allocation.
    unsafe {
        command.pre_exec(|| {
            nix::unistd::setsid()
                .map(|_| ())
                .map_err(std::io::Error::other)
        });
    }
}

#[cfg(not(unix))]
fn detach(_command: &mut Command) {}

async fn stop(paths: &Paths) -> Result<()> {
    if !daemon::is_running(paths)? {
        daemon::cleanup_discovery(paths);
        return Ok(());
    }
    let pid: i32 = fs::read_to_string(&paths.pid)
        .with_context(|| format!("read {}", paths.pid.display()))?
        .trim()
        .parse()
        .context("parse daemon pid")?;
    #[cfg(unix)]
    {
        use nix::{
            errno::Errno,
            sys::signal::{Signal, kill},
            unistd::Pid,
        };

        if let Err(error) = kill(Pid::from_raw(pid), Signal::SIGTERM)
            && error != Errno::ESRCH
        {
            return Err(error).context("signal daemon");
        }
    }
    #[cfg(not(unix))]
    {
        bail!("stop is not supported on this platform (pid {pid})");
    }

    let deadline = Instant::now() + Duration::from_secs(5);
    while daemon::is_running(paths)? {
        if Instant::now() >= deadline {
            bail!("timed out waiting for daemon pid {pid} to stop");
        }
        tokio::time::sleep(Duration::from_millis(25)).await;
    }
    daemon::cleanup_discovery(paths);
    Ok(())
}

fn status(paths: &Paths) -> Result<u8> {
    if !daemon::is_running(paths)? {
        println!("stopped");
        return Ok(1);
    }
    let port = read_port(paths)?;
    if let Ok(body) = http_request(port, "GET", "/api/status", None, STATUS_TIMEOUT)
        && let Ok(status) = serde_json::from_slice::<StatusResponse>(&body)
    {
        println!(
            "running pid={} port={} uptime={}s active_projects={} url={}",
            status.pid, status.port, status.uptime_secs, status.active_projects, status.url
        );
        return Ok(0);
    }

    let pid = fs::read_to_string(&paths.pid)
        .unwrap_or_else(|_| "unknown".to_owned())
        .trim()
        .to_owned();
    let active = persistence::load_snapshot(&paths.state)
        .unwrap_or_else(|_| Registry::default())
        .projects
        .values()
        .filter(|project| project.status == crate::model::LifecycleStatus::Active)
        .count();
    println!(
        "running pid={pid} port={port} uptime=unknown active_projects={active} url=http://127.0.0.1:{port}"
    );
    Ok(0)
}

fn publish_best_effort(paths: &Paths, event: &PublishEvent) {
    if !paths.port.is_file() || !paths.lock.is_file() || !daemon::is_running(paths).unwrap_or(false)
    {
        spool_event(paths, event);
        return;
    }
    let Ok(port) = read_port(paths) else {
        spool_event(paths, event);
        return;
    };
    let Ok(body) = serde_json::to_vec(event) else {
        return;
    };
    if http_request(port, "POST", "/api/publish", Some(&body), PUBLISH_TIMEOUT).is_err() {
        spool_event(paths, event);
    }
}

fn spool_event(paths: &Paths, event: &PublishEvent) {
    if paths.ensure().is_ok() {
        let _ =
            persistence::append_outbox(&paths.outbox, &paths.outbox_lock, event, 20 * 1024 * 1024);
    }
}

fn http_request(
    port: u16,
    method: &str,
    path: &str,
    body: Option<&[u8]>,
    timeout: Duration,
) -> Result<Vec<u8>> {
    let address = SocketAddr::new(IpAddr::V4(Ipv4Addr::LOCALHOST), port);
    let mut stream = TcpStream::connect_timeout(&address, timeout)?;
    stream.set_read_timeout(Some(timeout))?;
    stream.set_write_timeout(Some(timeout))?;
    let body = body.unwrap_or_default();
    write!(
        stream,
        "{method} {path} HTTP/1.1\r\nHost: 127.0.0.1:{port}\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n",
        body.len()
    )?;
    stream.write_all(body)?;
    stream.flush()?;
    let mut response = Vec::new();
    stream.read_to_end(&mut response)?;
    let separator = response
        .windows(4)
        .position(|window| window == b"\r\n\r\n")
        .ok_or_else(|| anyhow!("invalid HTTP response"))?;
    let headers = &response[..separator];
    if !headers.starts_with(b"HTTP/1.1 2") && !headers.starts_with(b"HTTP/1.0 2") {
        bail!("daemon returned a non-success HTTP response");
    }
    Ok(response[separator + 4..].to_vec())
}

fn read_port(paths: &Paths) -> Result<u16> {
    fs::read_to_string(&paths.port)
        .with_context(|| format!("read {}", paths.port.display()))?
        .trim()
        .parse()
        .context("parse daemon port")
}

async fn logs(paths: &Paths, follow: bool) -> Result<()> {
    paths.ensure()?;
    if !paths.log.exists() {
        return Ok(());
    }
    let mut file = OpenOptions::new().read(true).open(&paths.log)?;
    let mut output = String::new();
    file.read_to_string(&mut output)?;
    print!("{output}");
    std::io::stdout().flush()?;
    if !follow {
        return Ok(());
    }

    let mut offset = file.stream_position()?;
    loop {
        tokio::select! {
            result = tokio::signal::ctrl_c() => {
                result?;
                return Ok(());
            }
            () = tokio::time::sleep(Duration::from_millis(200)) => {
                file.seek(SeekFrom::Start(offset))?;
                output.clear();
                file.read_to_string(&mut output)?;
                if !output.is_empty() {
                    print!("{output}");
                    std::io::stdout().flush()?;
                    offset = file.stream_position()?;
                }
            }
        }
    }
}
