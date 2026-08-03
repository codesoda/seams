use std::{
    collections::BTreeMap,
    io::Read,
    path::{Path, PathBuf},
    process::{Command, Stdio},
    thread,
    time::Duration,
};

use chrono::Utc;
use wait_timeout::ChildExt;

use crate::model::{GitDetail, GitFile};

pub fn resolve_main_root(project_root: &str) -> String {
    let root = Path::new(project_root);
    let Some(common) = git_output(root, &["rev-parse", "--git-common-dir"]) else {
        return canonical_or_original(root);
    };
    let common_path = PathBuf::from(common.trim());
    let common_path = if common_path.is_absolute() {
        common_path
    } else {
        root.join(common_path)
    };
    let canonical = common_path.canonicalize().unwrap_or(common_path);
    if canonical.file_name().is_some_and(|name| name == ".git") {
        canonical
            .parent()
            .map_or_else(|| canonical_or_original(root), canonical_or_original)
    } else {
        canonical_or_original(root)
    }
}

pub fn read_detail(project_root: &str) -> Option<GitDetail> {
    let root = Path::new(project_root);
    if !root.is_dir() {
        return None;
    }
    let status = git_output(root, &["status", "--porcelain=v1", "-z"])?;
    let unstaged = git_output(root, &["diff", "--numstat"]).unwrap_or_default();
    let staged = git_output(root, &["diff", "--cached", "--numstat"]).unwrap_or_default();
    let branch = git_output(root, &["symbolic-ref", "--quiet", "--short", "HEAD"])
        .or_else(|| git_output(root, &["rev-parse", "--short", "HEAD"]))
        .map(|value| value.trim().to_owned())
        .filter(|value| !value.is_empty());
    let upstream = git_output(
        root,
        &[
            "rev-parse",
            "--abbrev-ref",
            "--symbolic-full-name",
            "@{upstream}",
        ],
    )
    .map(|value| value.trim().to_owned())
    .filter(|value| !value.is_empty());
    let (ahead, behind) = upstream
        .as_ref()
        .and_then(|_| {
            git_output(
                root,
                &["rev-list", "--left-right", "--count", "HEAD...@{upstream}"],
            )
        })
        .and_then(|value| parse_ahead_behind(&value))
        .unwrap_or_default();

    Some(build_detail(
        &status, &unstaged, &staged, branch, upstream, ahead, behind,
    ))
}

fn build_detail(
    status: &str,
    unstaged: &str,
    staged: &str,
    branch: Option<String>,
    upstream: Option<String>,
    ahead: u64,
    behind: u64,
) -> GitDetail {
    let mut files = parse_status(status);
    merge_numstat(&mut files, unstaged, false);
    merge_numstat(&mut files, staged, true);
    let added = files.values().map(|file| file.added).sum();
    let removed = files.values().map(|file| file.removed).sum();
    GitDetail {
        branch,
        upstream,
        ahead,
        behind,
        added,
        removed,
        files: files.into_values().collect(),
        refreshed_at: Utc::now(),
    }
}

fn parse_status(input: &str) -> BTreeMap<String, GitFile> {
    let mut files = BTreeMap::new();
    if input.contains('\0') {
        let mut records = input.split('\0');
        while let Some(record) = records.next() {
            if record.len() < 3 {
                continue;
            }
            let x = record.as_bytes()[0] as char;
            let y = record.as_bytes()[1] as char;
            insert_status(&mut files, x, y, record[3..].to_owned());
            if matches!(x, 'R' | 'C') {
                let _ = records.next();
            }
        }
    } else {
        for line in input.lines() {
            if line.len() < 3 {
                continue;
            }
            let x = line.as_bytes()[0] as char;
            let y = line.as_bytes()[1] as char;
            let mut path = line[3..].to_owned();
            if let Some((_, destination)) = path.rsplit_once(" -> ") {
                path = destination.to_owned();
            }
            insert_status(&mut files, x, y, path);
        }
    }
    files
}

fn insert_status(files: &mut BTreeMap<String, GitFile>, x: char, y: char, path: String) {
    let untracked = x == '?' && y == '?';
    files.insert(
        path.clone(),
        GitFile {
            path,
            staged: !untracked && x != ' ',
            unstaged: !untracked && y != ' ',
            untracked,
            added: 0,
            removed: 0,
        },
    );
}

fn merge_numstat(files: &mut BTreeMap<String, GitFile>, input: &str, staged: bool) {
    for line in input.lines() {
        let mut parts = line.splitn(3, '\t');
        let Some(added) = parts.next() else { continue };
        let Some(removed) = parts.next() else {
            continue;
        };
        let Some(path) = parts.next() else { continue };
        let file = files.entry(path.to_owned()).or_insert_with(|| GitFile {
            path: path.to_owned(),
            ..GitFile::default()
        });
        file.added = file.added.saturating_add(added.parse::<u64>().unwrap_or(0));
        file.removed = file
            .removed
            .saturating_add(removed.parse::<u64>().unwrap_or(0));
        if staged {
            file.staged = true;
        } else {
            file.unstaged = true;
        }
    }
}

fn parse_ahead_behind(input: &str) -> Option<(u64, u64)> {
    let mut parts = input.split_whitespace();
    Some((parts.next()?.parse().ok()?, parts.next()?.parse().ok()?))
}

fn git_output(root: &Path, arguments: &[&str]) -> Option<String> {
    let mut child = Command::new("git")
        .env("GIT_OPTIONAL_LOCKS", "0")
        .env("GIT_TERMINAL_PROMPT", "0")
        .arg("-c")
        .arg("core.fsmonitor=false")
        .arg("-c")
        .arg("diff.external=")
        .arg("-c")
        .arg("core.hooksPath=/dev/null")
        .arg("-C")
        .arg(root)
        .args(arguments)
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()
        .ok()?;
    let mut stdout = child.stdout.take()?;
    let reader = thread::spawn(move || {
        let mut bytes = Vec::new();
        stdout.read_to_end(&mut bytes).map(|_| bytes)
    });
    let status = match child.wait_timeout(Duration::from_secs(5)).ok()? {
        Some(status) => status,
        None => {
            let _ = child.kill();
            let _ = child.wait();
            let _ = reader.join();
            return None;
        }
    };
    let bytes = reader.join().ok()?.ok()?;
    status
        .success()
        .then(|| String::from_utf8_lossy(&bytes).into_owned())
}

fn canonical_or_original(path: &Path) -> String {
    path.canonicalize()
        .unwrap_or_else(|_| path.to_path_buf())
        .to_string_lossy()
        .into_owned()
}

#[cfg(test)]
mod tests {
    use std::{fs, process::Command};

    use tempfile::tempdir;

    use super::*;

    #[test]
    fn parses_porcelain_and_numstat() {
        let detail = build_detail(
            "M  staged file.rs\n M src/lib.rs\n?? new file.txt\nR  old.rs -> moved.rs\n",
            "4\t2\tsrc/lib.rs\n-\t-\tbinary.dat\n",
            "3\t1\tstaged file.rs\n2\t0\tmoved.rs\n",
            Some("feature".into()),
            Some("origin/main".into()),
            2,
            1,
        );
        assert_eq!(detail.added, 9);
        assert_eq!(detail.removed, 3);
        assert_eq!(detail.ahead, 2);
        assert!(
            detail
                .files
                .iter()
                .any(|file| file.path == "new file.txt" && file.untracked)
        );
        assert!(
            detail
                .files
                .iter()
                .any(|file| file.path == "moved.rs" && file.staged)
        );
    }

    #[test]
    fn reads_a_real_repository_without_shell_interpolation() {
        let directory = tempdir().unwrap();
        let root = directory.path().join("repo with spaces");
        fs::create_dir(&root).unwrap();
        assert!(
            Command::new("git")
                .arg("init")
                .arg("-q")
                .arg(&root)
                .status()
                .unwrap()
                .success()
        );
        fs::write(root.join("a file.txt"), "hello\n").unwrap();
        #[cfg(unix)]
        {
            use std::os::unix::fs::PermissionsExt;
            let marker = root.join("fsmonitor-ran");
            let monitor = root.join("monitor.sh");
            fs::write(
                &monitor,
                format!("#!/bin/sh\ntouch {}\nexit 0\n", marker.display()),
            )
            .unwrap();
            fs::set_permissions(&monitor, fs::Permissions::from_mode(0o755)).unwrap();
            assert!(
                Command::new("git")
                    .arg("-C")
                    .arg(&root)
                    .args(["config", "core.fsmonitor", monitor.to_str().unwrap()])
                    .status()
                    .unwrap()
                    .success()
            );
        }
        let detail = read_detail(root.to_str().unwrap()).unwrap();
        assert!(
            detail
                .files
                .iter()
                .any(|file| file.path == "a file.txt" && file.untracked)
        );
        assert_eq!(
            resolve_main_root(root.to_str().unwrap()),
            root.canonicalize().unwrap().to_string_lossy()
        );
        #[cfg(unix)]
        assert!(!root.join("fsmonitor-ran").exists());
    }
}
