//! Versioned contracts: `route-input.v1`, `route-decision.v1`, and the
//! route-description set handed to the Arch backend.
//!
//! Everything here is pure data + pure functions so contract behavior is
//! testable without model downloads.

use anyhow::{Result, bail};
use serde::{Deserialize, Serialize};

pub const ROUTE_INPUT_SCHEMA: &str = "seams.route-input.v1";
pub const ROUTE_DECISION_SCHEMA: &str = "seams.route-decision.v1";
/// Version of the task-variety taxonomy (10 kinds) and class set (5 classes).
pub const TAXONOMY_VERSION: &str = "seams-taxonomy-v1";

pub const MAX_REASONS: usize = 4;
pub const MAX_REASON_LEN: usize = 200;

/// Provider-neutral capability classes. Derive order = cost-ladder order.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum RouteClass {
    Utility,
    BalancedCoder,
    FrontierCoder,
    FrontierReasoner,
    AdversarialReviewer,
}

/// The 10 task varieties (the Arch route names).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum TaskKind {
    FileTestDiscovery,
    CallsiteTracing,
    MechanicalEdit,
    LocalizedImplementation,
    CrossCuttingImplementation,
    RootCauseDebugging,
    ArchitectureAndSeamSlicing,
    AdversarialReview,
    CommandVerification,
    EvidenceSynthesis,
}

pub const ALL_TASK_KINDS: [TaskKind; 10] = [
    TaskKind::FileTestDiscovery,
    TaskKind::CallsiteTracing,
    TaskKind::MechanicalEdit,
    TaskKind::LocalizedImplementation,
    TaskKind::CrossCuttingImplementation,
    TaskKind::RootCauseDebugging,
    TaskKind::ArchitectureAndSeamSlicing,
    TaskKind::AdversarialReview,
    TaskKind::CommandVerification,
    TaskKind::EvidenceSynthesis,
];

impl TaskKind {
    /// Fixed task-kind -> capability-class table (plan Appendix A2).
    /// Lane choices (`a→b` cells of the dispatch matrix) belong to policy,
    /// not this map.
    pub fn derived_class(self) -> RouteClass {
        match self {
            TaskKind::FileTestDiscovery => RouteClass::Utility,
            TaskKind::CallsiteTracing => RouteClass::BalancedCoder,
            // Policy may lift mechanical edits to balanced_coder.
            TaskKind::MechanicalEdit => RouteClass::Utility,
            TaskKind::LocalizedImplementation => RouteClass::BalancedCoder,
            TaskKind::CrossCuttingImplementation => RouteClass::FrontierCoder,
            TaskKind::RootCauseDebugging => RouteClass::FrontierReasoner,
            TaskKind::ArchitectureAndSeamSlicing => RouteClass::FrontierReasoner,
            TaskKind::AdversarialReview => RouteClass::AdversarialReviewer,
            TaskKind::CommandVerification => RouteClass::Utility,
            TaskKind::EvidenceSynthesis => RouteClass::BalancedCoder,
        }
    }

    /// Parse an exact route name (snake_case) into a task kind.
    pub fn from_route_name(name: &str) -> Option<TaskKind> {
        serde_json::from_value(serde_json::Value::String(name.to_string())).ok()
    }

    pub fn route_name(self) -> String {
        match serde_json::to_value(self) {
            Ok(serde_json::Value::String(s)) => s,
            _ => unreachable!("task kinds serialize to strings"),
        }
    }
}

/// Stage-default task kind for backends (Supra) that cannot emit a variety.
/// Returns `(kind, stage_recognized)`.
pub fn stage_default_task_kind(stage: &str) -> (TaskKind, bool) {
    match stage.trim().to_ascii_lowercase().as_str() {
        "discovery" | "support" => (TaskKind::FileTestDiscovery, true),
        "scoping" | "carve" | "planning" | "master_planning" => {
            (TaskKind::ArchitectureAndSeamSlicing, true)
        }
        "implementation" => (TaskKind::LocalizedImplementation, true),
        "review" | "plan_review" | "report_review" => (TaskKind::AdversarialReview, true),
        "verification" => (TaskKind::CommandVerification, true),
        "reporting" | "github" => (TaskKind::EvidenceSynthesis, true),
        _ => (TaskKind::LocalizedImplementation, false),
    }
}

/// Point-in-time dispatch snapshot (`route-input.v1`). Never contains diffs,
/// verdicts, or file contents.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RouteInput {
    #[serde(default = "default_input_schema")]
    pub schema: String,
    pub stage: String,
    #[serde(default)]
    pub agent_role: String,
    #[serde(default)]
    pub issue: String,
    #[serde(default)]
    pub seam_id: String,
    #[serde(default)]
    pub tier: Option<u8>,
    #[serde(default)]
    pub risk_flags: Vec<String>,
    pub summary: String,
    #[serde(default)]
    pub expected_files: Vec<String>,
    #[serde(default)]
    pub languages: Vec<String>,
    #[serde(default)]
    pub depends_on: Vec<String>,
    #[serde(default = "default_attempt")]
    pub attempt: u32,
    #[serde(default)]
    pub prior_failures: Vec<String>,
    #[serde(default)]
    pub seam_kind: Option<String>,
}

fn default_input_schema() -> String {
    ROUTE_INPUT_SCHEMA.to_string()
}

fn default_attempt() -> u32 {
    1
}

impl RouteInput {
    pub fn validate(&self) -> Result<()> {
        if self.schema != ROUTE_INPUT_SCHEMA {
            bail!(
                "unsupported input schema {:?} (expected {ROUTE_INPUT_SCHEMA:?})",
                self.schema
            );
        }
        if self.summary.trim().is_empty() {
            bail!("route input requires a non-empty summary");
        }
        Ok(())
    }

    /// Minimal input for the ad-hoc quick form (`router route --router X "<prompt>"`).
    pub fn adhoc(prompt: &str) -> RouteInput {
        RouteInput {
            schema: ROUTE_INPUT_SCHEMA.to_string(),
            stage: "adhoc".to_string(),
            agent_role: String::new(),
            issue: String::new(),
            seam_id: String::new(),
            tier: None,
            risk_flags: Vec::new(),
            summary: prompt.to_string(),
            expected_files: Vec::new(),
            languages: Vec::new(),
            depends_on: Vec::new(),
            attempt: 1,
            prior_failures: Vec::new(),
            seam_kind: None,
        }
    }
}

/// `route-decision.v1`. `valid: false` means the caller must fail closed to
/// the role's registry default; classification fields are null in that case.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RouteDecision {
    pub schema: String,
    pub backend: String,
    pub backend_model: String,
    pub task_kind: Option<TaskKind>,
    pub route: Option<RouteClass>,
    pub review_route: Option<RouteClass>,
    pub reasoning_demand: Option<u8>,
    pub uncertainty: Option<u8>,
    pub confidence: f32,
    pub reasons: Vec<String>,
    pub valid: bool,
}

impl RouteDecision {
    pub fn fail_closed(backend: &str, backend_model: &str, reason: &str) -> RouteDecision {
        RouteDecision {
            schema: ROUTE_DECISION_SCHEMA.to_string(),
            backend: backend.to_string(),
            backend_model: backend_model.to_string(),
            task_kind: None,
            route: None,
            review_route: None,
            reasoning_demand: None,
            uncertainty: None,
            confidence: 0.0,
            reasons: bound_reasons(vec![reason.to_string()]),
            valid: false,
        }
    }
}

/// Cap reason list size and individual reason length.
pub fn bound_reasons(reasons: Vec<String>) -> Vec<String> {
    reasons
        .into_iter()
        .take(MAX_REASONS)
        .map(|r| {
            if r.chars().count() > MAX_REASON_LEN {
                r.chars().take(MAX_REASON_LEN).collect()
            } else {
                r
            }
        })
        .collect()
}

/// One Arch route entry: `{name, description}`.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RouteEntry {
    pub name: String,
    pub description: String,
}

/// The versioned route-description set (`router/routes/seams-v1.json`).
#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(transparent)]
pub struct RouteSet(pub Vec<RouteEntry>);

/// Built-in default route set, compiled into the binary so SEAMS callers
/// never have to pass `--routes`.
pub const BUILTIN_ROUTES_JSON: &str = include_str!("../routes/seams-v1.json");
pub const BUILTIN_ROUTES_VERSION: &str = "seams-v1";

impl RouteSet {
    pub fn builtin() -> RouteSet {
        serde_json::from_str(BUILTIN_ROUTES_JSON).expect("built-in routes JSON must parse")
    }

    /// Every name must be a known task kind, no duplicates, all 10 present,
    /// non-empty descriptions.
    pub fn validate(&self) -> Result<()> {
        let mut seen = Vec::new();
        for entry in &self.0 {
            let Some(kind) = TaskKind::from_route_name(&entry.name) else {
                bail!("route name {:?} is not a known task kind", entry.name);
            };
            if seen.contains(&kind) {
                bail!("duplicate route name {:?}", entry.name);
            }
            if entry.description.trim().is_empty() {
                bail!("route {:?} has an empty description", entry.name);
            }
            seen.push(kind);
        }
        for kind in ALL_TASK_KINDS {
            if !seen.contains(&kind) {
                bail!("route set is missing task kind {:?}", kind.route_name());
            }
        }
        Ok(())
    }

    pub fn contains(&self, name: &str) -> bool {
        self.0.iter().any(|entry| entry.name == name)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn builtin_routes_are_valid() {
        RouteSet::builtin().validate().expect("built-in routes must validate");
    }

    #[test]
    fn task_kind_round_trips_through_route_names() {
        for kind in ALL_TASK_KINDS {
            let name = kind.route_name();
            assert_eq!(TaskKind::from_route_name(&name), Some(kind), "{name}");
        }
        assert_eq!(TaskKind::from_route_name("other"), None);
        assert_eq!(TaskKind::from_route_name("Mechanical_Edit"), None);
    }

    #[test]
    fn derived_class_table_matches_plan_appendix_a2() {
        use RouteClass::*;
        use TaskKind::*;
        let expected = [
            (FileTestDiscovery, Utility),
            (CallsiteTracing, BalancedCoder),
            (MechanicalEdit, Utility),
            (LocalizedImplementation, BalancedCoder),
            (CrossCuttingImplementation, FrontierCoder),
            (RootCauseDebugging, FrontierReasoner),
            (ArchitectureAndSeamSlicing, FrontierReasoner),
            (AdversarialReview, AdversarialReviewer),
            (CommandVerification, Utility),
            (EvidenceSynthesis, BalancedCoder),
        ];
        for (kind, class) in expected {
            assert_eq!(kind.derived_class(), class, "{kind:?}");
        }
    }

    #[test]
    fn reasons_are_bounded() {
        let long = "x".repeat(500);
        let bounded = bound_reasons(vec![long; 10]);
        assert_eq!(bounded.len(), MAX_REASONS);
        assert!(bounded.iter().all(|r| r.chars().count() == MAX_REASON_LEN));
    }

    #[test]
    fn fail_closed_decision_is_schema_valid_and_invalid() {
        let d = RouteDecision::fail_closed("supra", "m@rev", "unparseable_output");
        assert!(!d.valid);
        assert!(d.route.is_none() && d.task_kind.is_none() && d.review_route.is_none());
        let json = serde_json::to_string(&d).unwrap();
        let back: RouteDecision = serde_json::from_str(&json).unwrap();
        assert_eq!(back.schema, ROUTE_DECISION_SCHEMA);
        assert!(!back.valid);
    }
}
