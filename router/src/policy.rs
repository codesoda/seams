//! `router decide` — the deterministic, pure-function policy step applied
//! *after* backend inference (issue #11 hard routing and escalation rules).
//!
//! Invariants (property-tested):
//! - The final class is never below any applicable floor.
//! - Low confidence never downgrades; it escalates one class.
//! - Fail-closed selection is byte-identical to the role's registry default
//!   (which mirrors today's frontmatter).
//! - Thinking is never below the class default; bumps only raise it.
//! - With an alternate reviewer model configured, the reviewer family
//!   differs from the author family.
//! - The router can never remove a human gate or reduce mandatory
//!   verification (structural: this step only selects models/effort).

use serde::{Deserialize, Serialize};

use crate::registry::{
    Registry, bump_thinking, class_rank, escalate, model_family, thinking_rank,
};
use crate::schema::{RouteClass, RouteDecision, RouteInput};

pub const ROUTE_SELECTION_SCHEMA: &str = "seams.route-selection.v1";
pub const POLICY_VERSION: &str = "seams-policy-v1";

/// Final selection: what the coordinator passes as Agent-tool params in
/// enforce mode, and what shadow-mode route records log.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RouteSelection {
    pub schema: String,
    pub role: String,
    pub class: Option<RouteClass>,
    pub model: String,
    pub thinking: String,
    pub review_class: RouteClass,
    /// Policy overrides applied, in application order:
    /// `fail_closed`, `low_confidence`, `escalation`, `risk_floor`,
    /// `tier_floor`, `review_floor`, `downshift`, `thinking_bump`,
    /// `independence`.
    pub overrides: Vec<String>,
    pub fail_closed: bool,
    pub policy_version: String,
}

/// Stage groups the floors care about.
fn is_planning_stage(stage: &str) -> bool {
    matches!(
        stage.trim().to_ascii_lowercase().as_str(),
        "scoping" | "carve" | "planning" | "master_planning"
    )
}

fn is_implementation_stage(stage: &str) -> bool {
    stage.trim().eq_ignore_ascii_case("implementation")
}

fn is_review_stage(stage: &str) -> bool {
    matches!(
        stage.trim().to_ascii_lowercase().as_str(),
        "review" | "plan_review" | "report_review"
    )
}

/// Effective tier: declared tier raised to 3 when any risk flag matches a
/// configured risk-floor domain substring (`effective = max(declared, floor)`).
pub fn effective_tier(input: &RouteInput, registry: &Registry) -> (u8, bool) {
    let declared = input.tier.unwrap_or(0);
    let risk_hit = input.risk_flags.iter().any(|flag| {
        let flag = flag.to_ascii_lowercase();
        registry
            .policy
            .risk_floors
            .iter()
            .any(|domain| flag.contains(&domain.to_ascii_lowercase()))
    });
    if risk_hit { (declared.max(3), true) } else { (declared, false) }
}

/// Pure decision: `(input, decision, registry, role, author_model)` →
/// final `(model, thinking)` selection plus the overrides applied.
///
/// Errors are configuration errors (unknown role); model weirdness never
/// reaches here — `decision.valid == false` fails closed to the role default.
pub fn decide(
    input: &RouteInput,
    decision: &RouteDecision,
    registry: &Registry,
    role: &str,
    author_model: Option<&str>,
) -> anyhow::Result<RouteSelection> {
    let Some(role_default) = registry.defaults.get(role) else {
        anyhow::bail!("role {role:?} has no [defaults] entry in the routing config");
    };
    let mut overrides: Vec<String> = Vec::new();

    // Rule: invalid output fails closed — the role's registry default,
    // byte-identical to today's frontmatter assignment.
    let (Some(mut class), true) = (decision.route, decision.valid) else {
        return Ok(RouteSelection {
            schema: ROUTE_SELECTION_SCHEMA.to_string(),
            role: role.to_string(),
            class: None,
            model: role_default.model.clone(),
            thinking: role_default.thinking.clone(),
            review_class: RouteClass::AdversarialReviewer,
            overrides: vec!["fail_closed".to_string()],
            fail_closed: true,
            policy_version: POLICY_VERSION.to_string(),
        });
    };

    // Rule: low confidence routes *up*, never down.
    if decision.confidence < registry.policy.confidence_floor {
        let escalated = escalate(class);
        if escalated != class {
            class = escalated;
            overrides.push("low_confidence".to_string());
        }
    }

    // Rule: failed verification / retry escalates one class.
    if input.attempt > 1 || !input.prior_failures.is_empty() {
        let escalated = escalate(class);
        if escalated != class {
            class = escalated;
            overrides.push("escalation".to_string());
        }
    }

    // Rule: risk-floor domains force effective tier 3; tier floors then apply.
    let (tier, risk_hit) = effective_tier(input, registry);
    if risk_hit {
        overrides.push("risk_floor".to_string());
    }

    let mut apply_floor = |current: RouteClass, floor: RouteClass, label: &str| -> RouteClass {
        match (class_rank(current), class_rank(floor)) {
            (Some(cur), Some(min)) if cur < min => {
                overrides.push(label.to_string());
                floor
            }
            // A ladder floor never demotes the reviewer lane.
            _ => current,
        }
    };

    if tier >= 3 {
        if is_planning_stage(&input.stage) {
            class = apply_floor(class, registry.minimums.tier3_planning, "tier_floor");
        }
        if is_implementation_stage(&input.stage) {
            class = apply_floor(class, registry.minimums.tier3_implementation, "tier_floor");
        }
    }

    // Rule: review dispatches always run in the reviewer lane.
    if is_review_stage(&input.stage) && class != registry.minimums.review {
        class = registry.minimums.review;
        overrides.push("review_floor".to_string());
    }

    let entry = registry.class(class);
    let mut model = entry.model.clone();
    let mut thinking = entry.thinking.clone();

    // Rule: within-class downshift — the cheaper (model, thinking) rung — is
    // taken only when EVERY pressure signal is absent: low demand, confident
    // decision, first attempt, no prior failures, and no floor/escalation
    // override applied above. Floored or escalated selections never downshift,
    // review lanes never downshift, and a downshift never changes the class.
    let mut downshifted = false;
    if let Some(rung) = &entry.downshift
        && registry.policy.downshift_at_demand > 0
        && overrides.is_empty()
        && !is_review_stage(&input.stage)
        && tier < 3
        && input.attempt <= 1
        && input.prior_failures.is_empty()
        && decision.confidence >= registry.policy.confidence_floor
        && decision.reasoning_demand.is_some_and(|d| d <= registry.policy.downshift_at_demand)
    {
        model = rung.model.clone();
        thinking = rung.thinking.clone();
        downshifted = true;
        overrides.push("downshift".to_string());
    }

    // Rule: thinking may be raised (never lowered) within a class from the
    // router's reasoning_demand — a cheaper rung before class escalation.
    // (Mutually exclusive with downshift by construction: bump triggers on
    // high demand, downshift on low.)
    if !downshifted
        && let Some(demand) = decision.reasoning_demand
        && demand >= registry.policy.thinking_bump_at_demand {
            let bumped = bump_thinking(&thinking).to_string();
            if thinking_rank(&bumped) > thinking_rank(&thinking) {
                thinking = bumped;
                overrides.push("thinking_bump".to_string());
            }
        }

    // Rule: reviewer model family must differ from the author's family
    // (provider-level). Enforced via the class's alternate_model.
    if registry.policy.independent_review
        && class == RouteClass::AdversarialReviewer
        && let Some(author) = author_model
        && model_family(author) == model_family(&model)
    {
        if let Some(alternate) = &entry.alternate_model {
            if model_family(alternate) != model_family(author) {
                model = alternate.clone();
                overrides.push("independence".to_string());
            }
        } else {
            overrides.push("independence_unresolved".to_string());
        }
    }

    Ok(RouteSelection {
        schema: ROUTE_SELECTION_SCHEMA.to_string(),
        role: role.to_string(),
        class: Some(class),
        model,
        thinking,
        review_class: RouteClass::AdversarialReviewer,
        overrides,
        fail_closed: false,
        policy_version: POLICY_VERSION.to_string(),
    })
}
