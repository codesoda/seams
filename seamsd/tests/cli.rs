use std::{
    fs,
    io::{Read, Write},
    net::TcpStream,
    process::Command,
    thread,
    time::Duration,
};

use tempfile::tempdir;

fn binary() -> &'static std::path::Path {
    assert_cmd::cargo::cargo_bin!("seamsd")
}

#[test]
fn absent_daemon_publish_is_silent_success() {
    let home = tempdir().unwrap();
    let output = Command::new(binary())
        .env("SEAMSD_HOME", home.path())
        .args(["publish", "--project", "/repo", "--event", "heartbeat"])
        .output()
        .unwrap();
    assert!(output.status.success());
    assert!(output.stdout.is_empty());
    assert!(output.stderr.is_empty());
    assert!(home.path().join("outbox.jsonl").exists());

    assert!(
        Command::new(binary())
            .env("SEAMSD_HOME", home.path())
            .args(["start", "--port", "0", "--no-open"])
            .status()
            .unwrap()
            .success()
    );
    assert!(
        Command::new(binary())
            .env("SEAMSD_HOME", home.path())
            .arg("stop")
            .status()
            .unwrap()
            .success()
    );
    let snapshot: serde_json::Value =
        serde_json::from_slice(&fs::read(home.path().join("state.json")).unwrap()).unwrap();
    assert_eq!(snapshot["projects"]["/repo"]["stage"], "scoping");
    assert!(!home.path().join("outbox.jsonl").exists());
}

#[cfg(target_os = "macos")]
#[test]
fn detached_start_opens_the_web_ui_by_default() {
    use std::os::unix::fs::PermissionsExt;

    let home = tempdir().unwrap();
    let tools = home.path().join("tools");
    let capture = home.path().join("opened-url");
    fs::create_dir(&tools).unwrap();
    let opener = tools.join("open");
    fs::write(
        &opener,
        "#!/bin/sh\nprintf '%s\\n' \"$1\" > \"$SEAMSD_OPEN_CAPTURE\"\n",
    )
    .unwrap();
    fs::set_permissions(&opener, fs::Permissions::from_mode(0o755)).unwrap();
    let path = format!(
        "{}:{}",
        tools.display(),
        std::env::var("PATH").unwrap_or_default()
    );

    let start = Command::new(binary())
        .env("SEAMSD_HOME", home.path())
        .env("SEAMSD_OPEN_CAPTURE", &capture)
        .env("PATH", path)
        .args(["start", "--port", "0"])
        .output()
        .unwrap();
    assert!(
        start.status.success(),
        "{}",
        String::from_utf8_lossy(&start.stderr)
    );
    for _ in 0..100 {
        if capture.is_file() {
            break;
        }
        thread::sleep(Duration::from_millis(10));
    }
    let url = fs::read_to_string(&capture).unwrap();
    let port = fs::read_to_string(home.path().join("seamsd.port")).unwrap();
    assert_eq!(url.trim(), format!("http://127.0.0.1:{}", port.trim()));

    assert!(
        Command::new(binary())
            .env("SEAMSD_HOME", home.path())
            .arg("stop")
            .status()
            .unwrap()
            .success()
    );
}

#[cfg(target_os = "macos")]
#[test]
fn open_reopens_the_ui_of_a_running_daemon() {
    use std::os::unix::fs::PermissionsExt;

    let home = tempdir().unwrap();
    let tools = home.path().join("tools");
    let capture = home.path().join("opened-url");
    fs::create_dir(&tools).unwrap();
    let opener = tools.join("open");
    fs::write(
        &opener,
        "#!/bin/sh\nprintf '%s\\n' \"$1\" > \"$SEAMSD_OPEN_CAPTURE\"\n",
    )
    .unwrap();
    fs::set_permissions(&opener, fs::Permissions::from_mode(0o755)).unwrap();
    let path = format!(
        "{}:{}",
        tools.display(),
        std::env::var("PATH").unwrap_or_default()
    );

    // A stopped daemon must not be started when the caller opted out.
    let refused = Command::new(binary())
        .env("SEAMSD_HOME", home.path())
        .args(["open", "--no-start"])
        .output()
        .unwrap();
    assert_eq!(refused.status.code(), Some(1));
    assert_eq!(String::from_utf8(refused.stdout).unwrap(), "stopped\n");
    assert!(!capture.exists());

    assert!(
        Command::new(binary())
            .env("SEAMSD_HOME", home.path())
            .args(["start", "--port", "0", "--no-open"])
            .status()
            .unwrap()
            .success()
    );
    let expected = format!(
        "http://127.0.0.1:{}",
        fs::read_to_string(home.path().join("seamsd.port"))
            .unwrap()
            .trim()
    );

    // The already-running daemon is reused: same port, no restart.
    let opened = Command::new(binary())
        .env("SEAMSD_HOME", home.path())
        .env("SEAMSD_OPEN_CAPTURE", &capture)
        .env("PATH", &path)
        .arg("open")
        .output()
        .unwrap();
    assert!(
        opened.status.success(),
        "{}",
        String::from_utf8_lossy(&opened.stderr)
    );
    for _ in 0..100 {
        if capture.is_file() {
            break;
        }
        thread::sleep(Duration::from_millis(10));
    }
    assert_eq!(fs::read_to_string(&capture).unwrap().trim(), expected);

    // `--print` is the headless/scripting path and launches no browser.
    fs::remove_file(&capture).unwrap();
    let printed = Command::new(binary())
        .env("SEAMSD_HOME", home.path())
        .env("SEAMSD_OPEN_CAPTURE", &capture)
        .env("PATH", &path)
        .args(["open", "--print"])
        .output()
        .unwrap();
    assert!(printed.status.success());
    assert_eq!(String::from_utf8(printed.stdout).unwrap().trim(), expected);
    thread::sleep(Duration::from_millis(50));
    assert!(!capture.exists());

    assert!(
        Command::new(binary())
            .env("SEAMSD_HOME", home.path())
            .arg("stop")
            .status()
            .unwrap()
            .success()
    );
}

#[test]
fn stopped_status_is_clear_and_nonzero() {
    let home = tempdir().unwrap();
    let output = Command::new(binary())
        .env("SEAMSD_HOME", home.path())
        .arg("status")
        .output()
        .unwrap();
    assert_eq!(output.status.code(), Some(1));
    assert_eq!(String::from_utf8(output.stdout).unwrap(), "stopped\n");
    assert!(output.stderr.is_empty());
}

#[test]
fn detached_lifecycle_publish_status_and_logs() {
    let home = tempdir().unwrap();
    let start = Command::new(binary())
        .env("SEAMSD_HOME", home.path())
        .args(["start", "--port", "0", "--no-open"])
        .output()
        .unwrap();
    assert!(
        start.status.success(),
        "{}",
        String::from_utf8_lossy(&start.stderr)
    );
    let idempotent_start = Command::new(binary())
        .env("SEAMSD_HOME", home.path())
        .args(["start", "--port", "0", "--no-open"])
        .output()
        .unwrap();
    assert!(idempotent_start.status.success());

    let publish = Command::new(binary())
        .env("SEAMSD_HOME", home.path())
        .args([
            "publish",
            "--project",
            "/repo/worktree",
            "--main-root",
            "/repo",
            "--project-name",
            "demo",
            "--event",
            "command",
            "--command",
            "verify",
            "--agent",
            "seam-verifier",
            "--seam",
            "s1",
            "--json",
            r#"{"summary":"verified"}"#,
        ])
        .output()
        .unwrap();
    assert!(publish.status.success());
    assert!(publish.stdout.is_empty());
    assert!(publish.stderr.is_empty());

    let status = Command::new(binary())
        .env("SEAMSD_HOME", home.path())
        .arg("status")
        .output()
        .unwrap();
    assert!(status.status.success());
    let status_text = String::from_utf8(status.stdout).unwrap();
    assert!(status_text.contains("running pid="));
    assert!(status_text.contains("active_projects=1"));
    assert!(status_text.contains("url=http://127.0.0.1:"));

    // Keep a real SSE response open across stop; graceful shutdown must close
    // long-lived UI streams rather than timing out on the browser connection.
    let port = fs::read_to_string(home.path().join("seamsd.port"))
        .unwrap()
        .trim()
        .parse::<u16>()
        .unwrap();
    let mut sse = TcpStream::connect(("127.0.0.1", port)).unwrap();
    sse.set_read_timeout(Some(Duration::from_secs(1))).unwrap();
    write!(
        sse,
        "GET /api/events HTTP/1.1\r\nHost: 127.0.0.1:{port}\r\nConnection: keep-alive\r\n\r\n"
    )
    .unwrap();
    let mut initial = [0_u8; 512];
    let read = sse.read(&mut initial).unwrap();
    assert!(String::from_utf8_lossy(&initial[..read]).contains("200 OK"));

    // Simulate an event spooled in the narrow startup/readiness race. The
    // running worker must drain it without requiring another restart.
    fs::write(
        home.path().join("outbox.jsonl"),
        format!(
            "{{\"project_root\":\"/late\",\"main_root\":\"/late\",\"ts\":\"{}\",\"kind\":\"heartbeat\",\"detail\":{{}}}}\n",
            chrono::Utc::now().to_rfc3339()
        ),
    )
    .unwrap();
    thread::sleep(Duration::from_millis(600));

    let logs = Command::new(binary())
        .env("SEAMSD_HOME", home.path())
        .arg("logs")
        .output()
        .unwrap();
    assert!(logs.status.success());
    assert!(
        String::from_utf8(logs.stdout)
            .unwrap()
            .contains("started pid=")
    );

    let stop = Command::new(binary())
        .env("SEAMSD_HOME", home.path())
        .arg("stop")
        .output()
        .unwrap();
    assert!(
        stop.status.success(),
        "{}",
        String::from_utf8_lossy(&stop.stderr)
    );
    thread::sleep(Duration::from_millis(50));
    assert!(!home.path().join("seamsd.pid").exists());
    assert!(!home.path().join("seamsd.port").exists());
    assert!(home.path().join("state.json").exists());
    let snapshot: serde_json::Value =
        serde_json::from_slice(&fs::read(home.path().join("state.json")).unwrap()).unwrap();
    assert_eq!(snapshot["projects"]["/repo/worktree"]["stage"], "verifying");
    assert_eq!(snapshot["projects"]["/late"]["stage"], "scoping");
    let events = fs::read_to_string(home.path().join("events.jsonl")).unwrap();
    assert!(events.contains("verified"));

    let restart = Command::new(binary())
        .env("SEAMSD_HOME", home.path())
        .args(["start", "--port", "0", "--no-open"])
        .output()
        .unwrap();
    assert!(restart.status.success());
    let restored_status = Command::new(binary())
        .env("SEAMSD_HOME", home.path())
        .arg("status")
        .output()
        .unwrap();
    assert!(
        String::from_utf8(restored_status.stdout)
            .unwrap()
            .contains("active_projects=2")
    );
    assert!(
        Command::new(binary())
            .env("SEAMSD_HOME", home.path())
            .arg("stop")
            .status()
            .unwrap()
            .success()
    );
}
