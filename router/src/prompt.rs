//! Deterministic rendering of `route-input.v1` into the text both backends
//! see. The output of `render_dispatch_text` is part of the versioned prompt
//! contract (`prompt_version` in route records) — change it, bump the version.
//!
//! Rules (plan Appendix A1): fixed field order (stage, attempt, tier, risk,
//! surface, deps, task summary, prior failures); omit empty fields; truncate
//! summary to ~600 chars; never include diffs, verdicts, or file contents.

use crate::schema::RouteInput;

/// Version of the input-serialization contract below (and, for the Arch
/// backend, the surrounding model-card template in `arch.rs`).
pub const PROMPT_VERSION: &str = "seams-dispatch-v1";

pub const SUMMARY_MAX_CHARS: usize = 600;

pub fn render_dispatch_text(input: &RouteInput) -> String {
    let mut lines: Vec<String> = Vec::new();

    // Stage / seam / attempt.
    let mut head = format!("Dispatch: {} step", input.stage.trim());
    if !input.seam_id.trim().is_empty() {
        head.push_str(&format!(" for seam {}", input.seam_id.trim()));
    }
    head.push_str(&format!(" (attempt {}).", input.attempt));
    lines.push(head);

    // Tier + risk flags.
    let mut tier_line = String::new();
    if let Some(tier) = input.tier {
        tier_line.push_str(&format!("Tier {tier}."));
    }
    if !input.risk_flags.is_empty() {
        if !tier_line.is_empty() {
            tier_line.push(' ');
        }
        tier_line.push_str(&format!("Risk flags: {}.", input.risk_flags.join(", ")));
    }
    if !tier_line.is_empty() {
        lines.push(tier_line);
    }

    // Expected surface + dependencies.
    let mut surface = String::new();
    if !input.expected_files.is_empty() {
        let files = input.expected_files.len();
        let noun = if files == 1 { "file" } else { "files" };
        surface.push_str(&format!("Surface: {files} {noun}"));
        if !input.languages.is_empty() {
            surface.push_str(&format!(" ({})", input.languages.join(", ")));
        }
        surface.push('.');
    } else if !input.languages.is_empty() {
        surface.push_str(&format!("Languages: {}.", input.languages.join(", ")));
    }
    if !input.depends_on.is_empty() {
        if !surface.is_empty() {
            surface.push(' ');
        }
        let noun = if input.depends_on.len() == 1 { "seam" } else { "seams" };
        surface.push_str(&format!("Depends on {noun} {}.", input.depends_on.join(", ")));
    }
    if !surface.is_empty() {
        lines.push(surface);
    }

    // Task summary (truncated).
    lines.push(format!("Task: {}", truncate_chars(input.summary.trim(), SUMMARY_MAX_CHARS)));

    // Prior failures.
    if input.prior_failures.is_empty() {
        lines.push("Prior failures: none.".to_string());
    } else {
        lines.push(format!("Prior failures: {}.", input.prior_failures.join("; ")));
    }

    lines.join("\n")
}

fn truncate_chars(text: &str, max: usize) -> String {
    if text.chars().count() <= max {
        text.to_string()
    } else {
        let mut out: String = text.chars().take(max.saturating_sub(1)).collect();
        out.push('…');
        out
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::schema::RouteInput;

    fn fixture() -> RouteInput {
        serde_json::from_str(include_str!(
            "../tests/fixtures/route-input-tier3-implementation.json"
        ))
        .unwrap()
    }

    #[test]
    fn golden_render_tier3_implementation() {
        let text = render_dispatch_text(&fixture());
        let expected = "\
Dispatch: implementation step for seam 0007 (attempt 1).
Tier 3. Risk flags: selector-serving-behavior-change.
Surface: 1 file (rust, sql). Depends on seam 0006.
Task: Selector falls back to last-good snapshot when staleness exceeds threshold. Boundary: selector read path only; no schema or write-path changes.
Prior failures: none.";
        assert_eq!(text, expected);
    }

    #[test]
    fn empty_fields_are_omitted() {
        let input = RouteInput::adhoc("do the thing");
        let text = render_dispatch_text(&input);
        assert_eq!(
            text,
            "Dispatch: adhoc step (attempt 1).\nTask: do the thing\nPrior failures: none."
        );
    }

    #[test]
    fn summary_is_truncated_to_600_chars() {
        let mut input = RouteInput::adhoc("");
        input.summary = "x".repeat(1000);
        let text = render_dispatch_text(&input);
        let task_line = text.lines().find(|l| l.starts_with("Task: ")).unwrap();
        assert_eq!(task_line.chars().count(), "Task: ".chars().count() + 600);
        assert!(task_line.ends_with('…'));
    }
}
