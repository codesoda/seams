//! `router decide` — the deterministic, pure-function policy step applied
//! *after* backend inference (issue #11 hard routing and escalation rules).
//!
//! Every selection is a **(writer, reviewer) pair**: the reviewer is the
//! safety net that makes cheap/low-effort writers safe, so reviewer strength
//! keys off the writer rung, tier, risk, and escalation pressure — never
//! routed independently of the work it checks.
//!
//! Escalation is **effort-first** (cheapest rung first): one pressure signal
//! raises writer thinking and strengthens the reviewer; hard failure evidence
//! (retry / prior failures) escalates the writer class per the registry's
//! declared `escalates_to` chain.
//!
//! Invariants (property-tested):
//! - The final class is never below any applicable floor.
//! - Low confidence never downgrades; it escalates effort (and the reviewer).
//! - Failed attempts still escalate one full class (issue #11 hard rule).
//! - Fail-closed selection is byte-identical to the role's registry default.
//! - Thinking below the class default is only ever the declared downshift rung.
//! - The reviewer family differs from the writer family whenever a
//!   different-family candidate is configured.
//! - The router can never remove a human gate or reduce mandatory
//!   verification (structural: this step only selects models/effort).

use serde::{Deserialize, Serialize};

use crate::registry::{
    Registry, bump_thinking, class_rank, escalate, model_family, thinking_rank,
};
use crate::schema::{RouteClass, RouteDecision, RouteInput};

pub const ROUTE_SELECTION_SCHEMA: &str = "seams.route-selection.v1";
pub const POLICY_VERSION: &str = "seams-policy-v2";

/// Final selection: what the coordinator passes as Agent-tool params in
/// enforce mode, and what shadow-mode route records log.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RouteSelection {
    pub schema: String,
    pub role: String,
    pub class: Option<RouteClass>,
    /// The model+thinking for THIS dispatch (for review-stage dispatches this
    /// is the pair's reviewer).
    pub model: String,
    pub thinking: String,
    pub review_class: RouteClass,
    /// The pair's reviewer (always populated on valid selections).
    pub review_model: Option<String>,
    pub review_thinking: Option<String>,
    /// Policy overrides applied, in application order:
    /// `fail_closed`, `escalation_effort`, `escalation`, `risk_floor`,
    /// `tier_floor`, `review_floor`, `downshift`, `thinking_bump`,
    /// `review_strong`, `independence`, `independence_unresolved`.
    pub overrides: Vec<String>,
    pub fail_closed: bool,
    pub policy_version: String,
}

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

/// Pick the pair's reviewer: strength from pair risk, family independence
/// against the writer. Returns `(model, thinking, strong, independence_note)`.
fn select_reviewer(
    registry: &Registry,
    writer_model: &str,
    writer_class: RouteClass,
    writer_downshifted: bool,
    pressure: u32,
    tier: u8,
    risk_hit: bool,
) -> (String, String, bool, Option<&'static str>) {
    let entry = registry.class(RouteClass::AdversarialReviewer);

    // Strength rule: the cheaper/riskier the writing side, the stronger the
    // check. Cheap writer = utility/balanced rank.
    let cheap_writer = class_rank(writer_class).is_some_and(|rank| rank <= 1);
    let want_strong = entry.strong.is_some()
        && (writer_downshifted || cheap_writer || pressure > 0 || tier >= 3 || risk_hit);

    // Candidates in preference order for the chosen strength; family
    // independence picks the first whose provider differs from the writer's.
    let mut candidates: Vec<Rung2> = Vec::new();
    if want_strong
        && let Some(strong) = &entry.strong {
            candidates.push(Rung2 { model: strong.model.clone(), thinking: strong.thinking.clone() });
        }
    candidates.push(Rung2 { model: entry.model.clone(), thinking: entry.thinking.clone() });
    if let Some(alternate) = &entry.alternate_model {
        candidates.push(Rung2 { model: alternate.clone(), thinking: entry.thinking.clone() });
    }

    if registry.policy.independent_review {
        let writer_family = model_family(writer_model);
        if let Some(pick) = candidates.iter().find(|c| model_family(&c.model) != writer_family) {
            let independence_applied =
                model_family(&candidates[0].model) == writer_family;
            return (
                pick.model.clone(),
                pick.thinking.clone(),
                want_strong,
                if independence_applied { Some("independence") } else { None },
            );
        }
        // No different-family candidate configured: keep the preferred rung
        // but say so loudly in the overrides.
        let first = &candidates[0];
        return (first.model.clone(), first.thinking.clone(), want_strong, Some("independence_unresolved"));
    }

    let first = &candidates[0];
    (first.model.clone(), first.thinking.clone(), want_strong, None)
}

struct Rung2 {
    model: String,
    thinking: String,
}

/// Pure decision: `(input, decision, registry, role, author_model)` →
/// final (writer, reviewer) pair selection plus the overrides applied.
///
/// `author_model` (optional) is the known author of the artifact under
/// review, used for family independence on review-stage dispatches; for
/// non-review dispatches the pair's writer is the selection itself.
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
            review_model: None,
            review_thinking: None,
            overrides: vec!["fail_closed".to_string()],
            fail_closed: true,
            policy_version: POLICY_VERSION.to_string(),
        });
    };

    // ── Pressure (effort-first ladder) ──────────────────────────────────────
    // Low confidence = 1 step: raise writer effort + strengthen the reviewer
    // (cheapest rungs). Retry/prior failure = 2 steps: hard evidence — the
    // issue's locked rule says a failed attempt escalates one full CLASS.
    let mut pressure: u32 = 0;
    if decision.confidence < registry.policy.confidence_floor {
        pressure += 1;
    }
    if input.attempt > 1 || !input.prior_failures.is_empty() {
        pressure += 2;
    }

    // Class steps: one per full 2 pressure; the remainder is an effort step.
    let class_steps = pressure / 2;
    let effort_step = pressure % 2 == 1;
    if pressure > 0 && effort_step {
        overrides.push("escalation_effort".to_string());
    }
    for _ in 0..class_steps {
        let escalated = escalate(registry, class);
        if escalated != class {
            class = escalated;
            overrides.push("escalation".to_string());
        }
    }

    // ── Floors ──────────────────────────────────────────────────────────────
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

    let review_stage = is_review_stage(&input.stage);
    if review_stage && class != registry.minimums.review {
        class = registry.minimums.review;
        overrides.push("review_floor".to_string());
    }

    let entry = registry.class(class);
    let mut model = entry.model.clone();
    let mut thinking = entry.thinking.clone();

    // ── Downshift (zero pressure only) ──────────────────────────────────────
    let mut downshifted = false;
    if let Some(rung) = &entry.downshift
        && registry.policy.downshift_at_demand > 0
        && pressure == 0
        && overrides.is_empty()
        && !review_stage
        && tier < 3
        && decision.reasoning_demand.is_some_and(|d| d <= registry.policy.downshift_at_demand)
    {
        model = rung.model.clone();
        thinking = rung.thinking.clone();
        downshifted = true;
        overrides.push("downshift".to_string());
    }

    // ── Thinking raises (never below the rung we stand on) ──────────────────
    if !downshifted {
        let mut bumps = 0u32;
        if effort_step {
            bumps += 1;
        }
        if decision
            .reasoning_demand
            .is_some_and(|d| d >= registry.policy.thinking_bump_at_demand)
        {
            bumps += 1;
            overrides.push("thinking_bump".to_string());
        }
        for _ in 0..bumps.min(1) {
            // One rung total: effort pressure and demand both point the same
            // direction; a single bump is the intended granularity.
            let bumped = bump_thinking(&thinking).to_string();
            if thinking_rank(&bumped) > thinking_rank(&thinking) {
                thinking = bumped;
            }
        }
    }

    // ── The pair's reviewer ─────────────────────────────────────────────────
    // Writer reference for family independence: the artifact author when this
    // dispatch IS the review; otherwise the writer we just selected.
    let writer_reference = if review_stage {
        author_model.map(str::to_string).unwrap_or_else(|| model.clone())
    } else {
        model.clone()
    };
    let writer_class_for_pair = if review_stage {
        // Reviewer dispatches don't know the writer's class; treat unknown as
        // not-cheap so strength comes from tier/risk/pressure only.
        RouteClass::FrontierCoder
    } else {
        class
    };
    let (review_model, review_thinking, strong, independence_note) = select_reviewer(
        registry,
        &writer_reference,
        writer_class_for_pair,
        downshifted,
        pressure,
        tier,
        risk_hit,
    );
    if strong {
        overrides.push("review_strong".to_string());
    }
    if let Some(note) = independence_note {
        overrides.push(note.to_string());
    }

    // Review-stage dispatches run AS the pair's reviewer.
    if review_stage {
        model = review_model.clone();
        thinking = review_thinking.clone();
    }

    Ok(RouteSelection {
        schema: ROUTE_SELECTION_SCHEMA.to_string(),
        role: role.to_string(),
        class: Some(class),
        model,
        thinking,
        review_class: RouteClass::AdversarialReviewer,
        review_model: Some(review_model),
        review_thinking: Some(review_thinking),
        overrides,
        fail_closed: false,
        policy_version: POLICY_VERSION.to_string(),
    })
}
