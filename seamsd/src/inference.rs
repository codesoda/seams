use serde_json::Value;

use crate::{model::PublishEvent, stages};

pub fn infer_stage(event: &PublishEvent) -> Option<&'static str> {
    if event.kind == "terminal" {
        return Some("done");
    }

    // Lifecycle hooks are semantic milestones and outrank an attached state
    // snapshot (for example pre_verify is already verification even if the
    // durable ledger still says implementation_resume).
    if event.kind == "hook" {
        let hook = event
            .detail
            .get("event")
            .or_else(|| event.detail.get("hook"))
            .and_then(Value::as_str);
        if let Some(stage) = hook.and_then(stage_for_hook) {
            return Some(stage);
        }
    }

    if let Some(stage) = event.detail.get("stage").and_then(Value::as_str)
        && let Some(canonical) = normalize_stage(stage)
    {
        return Some(canonical);
    }

    // `ci-watch` is an explicit dwell state even when the GitHub handoff
    // agent owns the command (that agent otherwise maps to merging).
    if event.command.as_deref().and_then(stage_for_command) == Some("ci-watching") {
        return Some("ci-watching");
    }

    if let Some(stage) = event.agent.as_deref().and_then(stage_for_agent) {
        return Some(stage);
    }

    event.command.as_deref().and_then(stage_for_command)
}

pub fn normalize_stage(stage: &str) -> Option<&'static str> {
    if let Some((canonical, _)) = stages::STAGE_MAPPING
        .iter()
        .find(|(candidate, _)| *candidate == stage)
    {
        return Some(canonical);
    }
    match stage {
        "setup" => Some("scoping"),
        "master_plan"
        | "master_plan_unrecorded"
        | "master_plan_selection"
        | "master_plan_invalid"
        | "master_plan_revision"
        | "plan_draft"
        | "fresh_seam"
        | "scope_open"
        | "scope_recorded"
        | "plan_revision"
        | "plan_human_blocked" => Some("planning"),
        "master_plan_review"
        | "master_plan_human_review"
        | "master_plan_human_blocked"
        | "plan_review"
        | "plan_human_review" => Some("plan-review"),
        "implementation"
        | "implementation_resume"
        | "implementation_revision"
        | "slot_commit"
        | "slot_commit_reconcile"
        | "slot_blocked"
        | "apply_plan_update"
        | "research_open"
        | "research_active" => Some("implementing"),
        "verify" | "verification" => Some("verifying"),
        "e2e_verify" | "e2e_verification" => Some("e2e-verifying"),
        "report_write" | "report_revision" | "report_blocked" => Some("reporting"),
        "report_review" | "report_human_review" | "report_human_blocked" => {
            Some("report-reviewing")
        }
        "commit" | "commit_reconcile" | "handoff" => Some("merging"),
        "ci_watch" | "ci_watching" => Some("ci-watching"),
        "finished" => Some("done"),
        _ => None,
    }
}

fn stage_for_hook(hook: &str) -> Option<&'static str> {
    match hook {
        "setup_start" => Some("scoping"),
        "setup_complete" | "session_start" => Some("planning"),
        "seam_start" => Some("implementing"),
        "pre_verify" => Some("verifying"),
        "seam_end" => Some("done"),
        "session_done" => Some("done"),
        _ => None,
    }
}

fn stage_for_agent(agent: &str) -> Option<&'static str> {
    let agent = agent.to_ascii_lowercase();
    if agent.contains("report-review") {
        Some("report-reviewing")
    } else if agent.contains("plan-review") || agent.contains("master-plan-review") {
        Some("plan-review")
    } else if agent.contains("e2e") && agent.contains("verif") {
        Some("e2e-verifying")
    } else if agent.contains("implement") {
        Some("implementing")
    } else if agent.contains("verif") {
        Some("verifying")
    } else if agent.contains("report") {
        Some("reporting")
    } else if agent.contains("github") || agent.contains("merge") {
        Some("merging")
    } else if agent.contains("planner") {
        Some("planning")
    } else if agent.contains("coordinator") {
        Some("scoping")
    } else {
        None
    }
}

fn stage_for_command(command: &str) -> Option<&'static str> {
    let command = command.split_whitespace().next().unwrap_or(command);
    match command {
        "setup" | "scope" => Some("scoping"),
        "run" | "plan" => Some("planning"),
        "plan-review" | "review-plan" => Some("plan-review"),
        "implement" | "work" => Some("implementing"),
        "verify" => Some("verifying"),
        "e2e-verify" | "e2e" => Some("e2e-verifying"),
        "record" | "report" => Some("reporting"),
        "report-review" | "review-report" => Some("report-reviewing"),
        "merge" | "ship" => Some("merging"),
        "ci" | "ci-watch" | "watch-ci" => Some("ci-watching"),
        "done" | "cleanup" => Some("done"),
        _ => None,
    }
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::*;

    fn event() -> PublishEvent {
        PublishEvent {
            project_root: "/tmp/project".into(),
            main_root: None,
            project_name: None,
            plan_title: None,
            seams_version: None,
            ts: None,
            kind: "command".into(),
            command: None,
            agent: None,
            seam: None,
            detail: json!({}),
        }
    }

    #[test]
    fn explicit_stage_wins() {
        let mut value = event();
        value.command = Some("verify".into());
        value.agent = Some("seam-implementer".into());
        value.detail = json!({"stage": "report-reviewing"});
        assert_eq!(infer_stage(&value), Some("report-reviewing"));
    }

    #[test]
    fn durable_state_stages_normalize_to_canonical_taxonomy() {
        let mut value = event();
        value.detail = json!({"stage": "implementation_resume"});
        assert_eq!(infer_stage(&value), Some("implementing"));
        value.detail = json!({"stage": "report_review"});
        assert_eq!(infer_stage(&value), Some("report-reviewing"));
        value.detail = json!({"stage": "scope_open"});
        assert_eq!(infer_stage(&value), Some("planning"));
        value.detail = json!({"stage": "scope_recorded"});
        assert_eq!(infer_stage(&value), Some("planning"));
    }

    #[test]
    fn terminal_always_wins() {
        let mut value = event();
        value.kind = "terminal".into();
        value.detail = json!({"stage": "planning"});
        assert_eq!(infer_stage(&value), Some("done"));
    }

    #[test]
    fn agent_precedes_ambiguous_command_but_ci_watch_is_explicit() {
        let mut value = event();
        value.command = Some("plan".into());
        value.agent = Some("seam-e2e-verifier".into());
        assert_eq!(infer_stage(&value), Some("e2e-verifying"));
        value.command = Some("ci-watch".into());
        value.agent = Some("seam-github".into());
        assert_eq!(infer_stage(&value), Some("ci-watching"));
    }

    #[test]
    fn hook_events_map_and_outrank_attached_snapshots() {
        let mut value = event();
        value.kind = "hook".into();
        value.detail = json!({"event": "seam_start", "stage": "plan_review"});
        assert_eq!(infer_stage(&value), Some("implementing"));
        value.detail = json!({"event": "pre_verify", "stage": "implementation_resume"});
        assert_eq!(infer_stage(&value), Some("verifying"));
        value.detail = json!({"event": "seam_end", "stage": "fresh_seam"});
        assert_eq!(infer_stage(&value), Some("done"));
        value.detail = json!({"event": "session_done"});
        assert_eq!(infer_stage(&value), Some("done"));
    }
}
