//! Unit goldens + property tests for the `router decide` policy step,
//! run against the checked-in template registry so the shipped defaults are
//! what gets verified.

use proptest::prelude::*;
use router::policy::{RouteSelection, decide};
use router::registry::{Registry, class_rank, model_family, thinking_rank};
use router::schema::{ROUTE_DECISION_SCHEMA, RouteClass, RouteDecision, RouteInput, TaskKind};

const TEMPLATE_REGISTRY: &str = include_str!("../../template/config/_routing.toml");

fn registry() -> Registry {
    Registry::from_toml(TEMPLATE_REGISTRY).expect("template registry must validate")
}

fn input(stage: &str, tier: Option<u8>) -> RouteInput {
    let mut input = RouteInput::adhoc("policy test dispatch");
    input.stage = stage.to_string();
    input.tier = tier;
    input
}

fn valid_decision(route: RouteClass, confidence: f32, demand: u8) -> RouteDecision {
    RouteDecision {
        schema: ROUTE_DECISION_SCHEMA.to_string(),
        backend: "arch".to_string(),
        backend_model: "test@rev".to_string(),
        task_kind: Some(TaskKind::LocalizedImplementation),
        route: Some(route),
        review_route: Some(RouteClass::AdversarialReviewer),
        reasoning_demand: Some(demand),
        uncertainty: Some(3),
        confidence,
        reasons: vec![],
        valid: true,
    }
}

fn invalid_decision() -> RouteDecision {
    RouteDecision::fail_closed("arch", "test@rev", "unparseable_output")
}

fn sel(
    input: &RouteInput,
    decision: &RouteDecision,
    role: &str,
    author: Option<&str>,
) -> RouteSelection {
    decide(input, decision, &registry(), role, author).expect("known role")
}

// ── Unit goldens ─────────────────────────────────────────────────────────────

#[test]
fn template_registry_validates() {
    registry();
}

#[test]
fn fail_closed_is_byte_identical_to_role_default_for_every_role() {
    let registry = registry();
    for (role, default) in &registry.defaults {
        let s = decide(
            &input("implementation", Some(2)),
            &invalid_decision(),
            &registry,
            role,
            None,
        )
        .unwrap();
        assert!(s.fail_closed);
        assert_eq!(s.model, default.model, "{role}");
        assert_eq!(s.thinking, default.thinking, "{role}");
        assert_eq!(s.overrides, vec!["fail_closed".to_string()]);
        assert!(s.class.is_none());
    }
}

#[test]
fn unknown_role_is_an_operational_error() {
    let err = decide(
        &input("implementation", Some(1)),
        &invalid_decision(),
        &registry(),
        "not-a-role",
        None,
    );
    assert!(err.is_err());
}

#[test]
fn tier3_implementation_floors_balanced_to_frontier_coder() {
    // The Arch corpus golden for the tier-3 fixture recommends
    // localized_implementation -> balanced_coder; the floor must lift it.
    let s = sel(
        &input("implementation", Some(3)),
        &valid_decision(RouteClass::BalancedCoder, 0.8, 3),
        "seam-implementer",
        None,
    );
    assert_eq!(s.class, Some(RouteClass::FrontierCoder));
    assert!(s.overrides.contains(&"tier_floor".to_string()));
    // Tier 3 pair: the reviewer runs the strong rung.
    assert!(s.overrides.contains(&"review_strong".to_string()));
}

#[test]
fn tier3_planning_floors_to_frontier_reasoner() {
    let s = sel(
        &input("planning", Some(3)),
        &valid_decision(RouteClass::Utility, 0.9, 3),
        "seam-planner",
        None,
    );
    assert_eq!(s.class, Some(RouteClass::FrontierReasoner));
}

#[test]
fn risk_flag_forces_tier3_floor_from_declared_tier1() {
    let mut i = input("implementation", Some(1));
    i.risk_flags = vec!["auth-token-rotation".to_string()];
    let s = sel(&i, &valid_decision(RouteClass::Utility, 0.9, 2), "seam-implementer", None);
    assert!(s.overrides.contains(&"risk_floor".to_string()));
    assert!(s.overrides.contains(&"tier_floor".to_string()));
    assert_eq!(s.class, Some(RouteClass::FrontierCoder));
}

#[test]
fn review_stage_always_routes_to_adversarial_reviewer() {
    for stage in ["review", "plan_review", "report_review"] {
        let s = sel(
            &input(stage, Some(1)),
            &valid_decision(RouteClass::Utility, 0.9, 2),
            "seam-plan-reviewer",
            None,
        );
        assert_eq!(s.class, Some(RouteClass::AdversarialReviewer), "{stage}");
        assert!(s.overrides.contains(&"review_floor".to_string()));
    }
}

#[test]
fn low_confidence_escalates_effort_first_not_class() {
    // One pressure signal takes the cheapest rungs: writer thinking up one,
    // reviewer strengthened — the class stays put (effort-first ladder).
    let registry = registry();
    let s = sel(
        &input("implementation", Some(1)),
        &valid_decision(RouteClass::Utility, 0.5, 2),
        "seam-implementer",
        None,
    );
    assert_eq!(s.class, Some(RouteClass::Utility)); // no class jump
    assert!(s.overrides.contains(&"escalation_effort".to_string()));
    assert!(s.overrides.contains(&"review_strong".to_string()));
    let default = &registry.class(RouteClass::Utility).thinking;
    assert!(
        router::registry::thinking_rank(&s.thinking) > router::registry::thinking_rank(default),
        "effort step must raise thinking above the class default"
    );
}

#[test]
fn low_confidence_plus_retry_escalates_class_and_effort() {
    let mut i = input("implementation", Some(1));
    i.attempt = 2;
    let s = sel(&i, &valid_decision(RouteClass::BalancedCoder, 0.5, 2), "seam-implementer", None);
    // 3 pressure steps = one class up + one effort step.
    assert_eq!(s.class, Some(RouteClass::FrontierCoder));
    assert!(s.overrides.contains(&"escalation".to_string()));
    assert!(s.overrides.contains(&"escalation_effort".to_string()));
}

#[test]
fn retry_or_prior_failure_escalates_one_class() {
    let mut i = input("implementation", Some(1));
    i.attempt = 2;
    let s = sel(&i, &valid_decision(RouteClass::BalancedCoder, 0.9, 2), "seam-implementer", None);
    assert_eq!(s.class, Some(RouteClass::FrontierCoder));
    assert!(s.overrides.contains(&"escalation".to_string()));

    let mut i = input("implementation", Some(1));
    i.prior_failures = vec!["verification failed: cargo test".to_string()];
    let s = sel(&i, &valid_decision(RouteClass::BalancedCoder, 0.9, 2), "seam-implementer", None);
    assert_eq!(s.class, Some(RouteClass::FrontierCoder));
}

#[test]
fn reasoning_demand_bumps_thinking_within_class() {
    let low = sel(
        &input("implementation", Some(1)),
        &valid_decision(RouteClass::BalancedCoder, 0.9, 3),
        "seam-implementer",
        None,
    );
    assert_eq!(low.thinking, "medium"); // class default, no bump
    let high = sel(
        &input("implementation", Some(1)),
        &valid_decision(RouteClass::BalancedCoder, 0.9, 4),
        "seam-implementer",
        None,
    );
    assert_eq!(high.class, Some(RouteClass::BalancedCoder)); // same class
    assert_eq!(high.thinking, "high"); // bumped one rung
    assert!(high.overrides.contains(&"thinking_bump".to_string()));
}

#[test]
fn downshift_taken_only_under_zero_pressure() {
    // Template registry: frontier_coder downshifts to (same model, medium).
    let calm = sel(
        &input("implementation", Some(2)),
        &valid_decision(RouteClass::FrontierCoder, 0.9, 2),
        "seam-implementer",
        None,
    );
    assert_eq!(calm.class, Some(RouteClass::FrontierCoder)); // class unchanged
    assert_eq!(calm.thinking, "low"); // rung taken (template: medium -> low)
    assert!(calm.overrides.contains(&"downshift".to_string()));

    // Any single pressure signal blocks the downshift.
    let mut retry = input("implementation", Some(2));
    retry.attempt = 2;
    let s = sel(&retry, &valid_decision(RouteClass::FrontierCoder, 0.9, 2), "seam-implementer", None);
    assert!(!s.overrides.contains(&"downshift".to_string()), "retry must block downshift");

    let s = sel(
        &input("implementation", Some(3)), // tier 3 (floored lane)
        &valid_decision(RouteClass::FrontierCoder, 0.9, 2),
        "seam-implementer",
        None,
    );
    assert!(!s.overrides.contains(&"downshift".to_string()), "tier 3 must never downshift");
    assert_eq!(s.thinking, "medium"); // template frontier_coder default

    let s = sel(
        &input("implementation", Some(2)),
        &valid_decision(RouteClass::FrontierCoder, 0.9, 4), // high demand
        "seam-implementer",
        None,
    );
    assert!(!s.overrides.contains(&"downshift".to_string()), "high demand must block downshift");
}

#[test]
fn every_valid_selection_is_a_pair() {
    // Non-review dispatch: selection carries writer AND reviewer, with the
    // reviewer family differing from the selected writer's.
    let s = sel(
        &input("implementation", Some(2)),
        &valid_decision(RouteClass::FrontierCoder, 0.9, 3),
        "seam-implementer",
        None,
    );
    let (rm, rt) = (s.review_model.clone().unwrap(), s.review_thinking.clone().unwrap());
    assert_ne!(model_family(&rm), model_family(&s.model), "pair must be cross-family");
    assert!(!rt.is_empty());

    // Fail-closed selections have no pair (role default flow).
    let f = sel(&input("implementation", Some(2)), &invalid_decision(), "seam-implementer", None);
    assert!(f.review_model.is_none() && f.review_thinking.is_none());
}

#[test]
fn cheap_or_downshifted_writer_gets_the_strong_reviewer() {
    let registry = registry();
    let _strong = registry.class(RouteClass::AdversarialReviewer).strong.clone().unwrap();

    // Cheap writer (utility = anthropic haiku in the template) => strength
    // wanted, but family independence outranks it: the strong rung (fable,
    // also anthropic) is demoted to the cross-family standard reviewer.
    let s = sel(
        &input("implementation", Some(1)),
        &valid_decision(RouteClass::Utility, 0.9, 3),
        "seam-implementer",
        None,
    );
    assert!(s.overrides.contains(&"review_strong".to_string()));
    assert_ne!(
        model_family(s.review_model.as_deref().unwrap()),
        model_family(&s.model),
        "independence outranks strength"
    );

    // Downshifted frontier writer (openai family) => the strong rung itself
    // (fable, anthropic) is cross-family and sticks.
    let s = sel(
        &input("implementation", Some(2)),
        &valid_decision(RouteClass::FrontierCoder, 0.9, 2),
        "seam-implementer",
        None,
    );
    assert!(s.overrides.contains(&"downshift".to_string()));
    assert!(s.overrides.contains(&"review_strong".to_string()));

    // Calm frontier writer at full rung => standard reviewer.
    let s = sel(
        &input("implementation", Some(2)),
        &valid_decision(RouteClass::FrontierCoder, 0.9, 3),
        "seam-implementer",
        None,
    );
    assert!(!s.overrides.contains(&"review_strong".to_string()));
}

#[test]
fn reviewer_family_independence_uses_alternate_model() {
    let s = sel(
        &input("review", Some(2)),
        &valid_decision(RouteClass::AdversarialReviewer, 0.9, 3),
        "seam-plan-reviewer",
        Some("openai-codex/gpt-5.6-sol"), // same family as the reviewer default
    );
    assert_eq!(model_family(&s.model), "anthropic");
    assert!(s.overrides.contains(&"independence".to_string()));

    // Different-family author keeps the class default reviewer.
    let s = sel(
        &input("review", Some(2)),
        &valid_decision(RouteClass::AdversarialReviewer, 0.9, 3),
        "seam-plan-reviewer",
        Some("anthropic/claude-fable-5"),
    );
    assert_eq!(model_family(&s.model), "openai-codex");
    assert!(!s.overrides.contains(&"independence".to_string()));
}

// ── Property tests ───────────────────────────────────────────────────────────

fn any_ladder_class() -> impl Strategy<Value = RouteClass> {
    prop_oneof![
        Just(RouteClass::Utility),
        Just(RouteClass::BalancedCoder),
        Just(RouteClass::FrontierCoder),
        Just(RouteClass::FrontierReasoner),
    ]
}

fn any_stage() -> impl Strategy<Value = String> {
    prop_oneof![
        Just("discovery".to_string()),
        Just("planning".to_string()),
        Just("implementation".to_string()),
        Just("review".to_string()),
        Just("verification".to_string()),
        Just("reporting".to_string()),
    ]
}

proptest! {
    #[test]
    fn never_below_applicable_floor(
        route in any_ladder_class(),
        stage in any_stage(),
        tier in proptest::option::of(1u8..=3),
        confidence in 0.0f32..=1.0,
        demand in 1u8..=5,
        attempt in 1u32..=3,
        risky in proptest::bool::ANY,
    ) {
        let registry = registry();
        let mut i = input(&stage, tier);
        i.attempt = attempt;
        if risky { i.risk_flags = vec!["schema-migration".to_string()]; }
        let s = decide(&i, &valid_decision(route, confidence, demand), &registry, "seam-implementer", None).unwrap();
        let class = s.class.unwrap();
        let tier_effective = if risky { 3 } else { tier.unwrap_or(0) };
        if tier_effective >= 3 {
            if stage == "planning" {
                prop_assert!(class_rank(class) >= class_rank(registry.minimums.tier3_planning));
            }
            if stage == "implementation" {
                prop_assert!(class_rank(class) >= class_rank(registry.minimums.tier3_implementation));
            }
        }
        if stage == "review" {
            prop_assert_eq!(class, registry.minimums.review);
        }
    }

    #[test]
    fn low_confidence_never_downgrades(
        route in any_ladder_class(),
        stage in any_stage(),
        tier in proptest::option::of(1u8..=3),
        demand in 1u8..=5,
    ) {
        let registry = registry();
        let i = input(&stage, tier);
        let confident = decide(&i, &valid_decision(route, 0.95, demand), &registry, "seam-implementer", None).unwrap();
        let doubtful = decide(&i, &valid_decision(route, 0.1, demand), &registry, "seam-implementer", None).unwrap();
        let (c, d) = (confident.class.unwrap(), doubtful.class.unwrap());
        if let (Some(c), Some(d)) = (class_rank(c), class_rank(d)) {
            prop_assert!(d >= c, "low confidence downgraded {c:?} -> {d:?}");
        }
    }

    #[test]
    fn thinking_never_below_class_default_except_declared_downshift(
        route in any_ladder_class(),
        stage in any_stage(),
        tier in proptest::option::of(1u8..=3),
        confidence in 0.0f32..=1.0,
        demand in 1u8..=5,
        attempt in 1u32..=3,
    ) {
        let registry = registry();
        let mut i = input(&stage, tier);
        i.attempt = attempt;
        let s = decide(&i, &valid_decision(route, confidence, demand), &registry, "seam-implementer", None).unwrap();
        let entry = registry.class(s.class.unwrap());
        if s.overrides.contains(&"downshift".to_string()) {
            // A downshift may only land exactly on the declared rung, never
            // change the class, and never fire under any pressure signal.
            let rung = entry.downshift.as_ref().expect("downshift override requires a rung");
            prop_assert_eq!(&s.model, &rung.model);
            prop_assert_eq!(&s.thinking, &rung.thinking);
            prop_assert!(attempt <= 1);
            prop_assert!(demand <= registry.policy.downshift_at_demand);
            prop_assert!(confidence >= registry.policy.confidence_floor);
            prop_assert!(tier.unwrap_or(0) < 3);
            prop_assert!(stage != "review");
        } else {
            prop_assert!(thinking_rank(&s.thinking) >= thinking_rank(&entry.thinking));
        }
    }

    #[test]
    fn fail_closed_always_equals_role_default(
        stage in any_stage(),
        tier in proptest::option::of(1u8..=3),
        attempt in 1u32..=3,
    ) {
        let registry = registry();
        for (role, default) in &registry.defaults {
            let mut i = input(&stage, tier);
            i.attempt = attempt;
            let s = decide(&i, &invalid_decision(), &registry, role, None).unwrap();
            prop_assert!(s.fail_closed);
            prop_assert_eq!(&s.model, &default.model);
            prop_assert_eq!(&s.thinking, &default.thinking);
        }
    }

    #[test]
    fn pair_reviewer_family_always_differs_from_writer(
        route in any_ladder_class(),
        stage in any_stage(),
        tier in proptest::option::of(1u8..=3),
        confidence in 0.0f32..=1.0,
        demand in 1u8..=5,
        attempt in 1u32..=3,
    ) {
        // The template registry has different-family candidates configured,
        // so every valid pair must be cross-family regardless of pressure,
        // floors, downshift, or strength.
        let registry = registry();
        let mut i = input(&stage, tier);
        i.attempt = attempt;
        let s = decide(&i, &valid_decision(route, confidence, demand), &registry, "seam-implementer", None).unwrap();
        if stage != "review" {
            let rm = s.review_model.expect("valid selections carry a pair");
            prop_assert_ne!(model_family(&rm), model_family(&s.model));
        }
    }

    #[test]
    fn reviewer_family_differs_from_author_when_alternate_exists(
        author in prop_oneof![
            Just("openai-codex/gpt-5.6-sol".to_string()),
            Just("anthropic/claude-fable-5".to_string()),
            Just("google/gemini-3-pro".to_string()),
        ],
        confidence in 0.0f32..=1.0,
        demand in 1u8..=5,
    ) {
        let registry = registry();
        let s = decide(
            &input("review", Some(2)),
            &valid_decision(RouteClass::AdversarialReviewer, confidence, demand),
            &registry,
            "seam-plan-reviewer",
            Some(&author),
        ).unwrap();
        prop_assert_ne!(model_family(&s.model), model_family(&author));
    }
}
