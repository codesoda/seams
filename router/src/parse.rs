//! Table-driven parser for the Supra-Router-51M free-text output and its
//! mapping into `route-decision.v1` (plan Appendix A4).
//!
//! Expected shape (case-insensitive, whitespace-tolerant, `|` or newline
//! separated):
//!   `Domain: <text> | Complexity: <1-5> | Math: <bool> | Code: <bool> |
//!    Route: <small|medium|big> model | Justification: <text>`
//!
//! Any missing/unparseable `Route` field ⇒ `valid: false` (fail closed).

use crate::schema::{
    ROUTE_DECISION_SCHEMA, RouteClass, RouteDecision, RouteInput, bound_reasons,
    stage_default_task_kind,
};

#[derive(Debug, Default, Clone, PartialEq)]
pub struct SupraFields {
    pub domain: Option<String>,
    pub complexity: Option<u8>,
    pub math: Option<bool>,
    pub code: Option<bool>,
    pub route: Option<SupraRoute>,
    pub justification: Option<String>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SupraRoute {
    Small,
    Medium,
    Big,
}

/// Parse the raw completion into labeled fields. Tolerates `|`-separated or
/// line-separated segments, arbitrary casing, and stray whitespace.
pub fn parse_supra_output(raw: &str) -> SupraFields {
    let mut fields = SupraFields::default();
    for segment in raw.split(['|', '\n']) {
        let Some((key, value)) = segment.split_once(':') else {
            continue;
        };
        let key = key.trim().to_ascii_lowercase();
        let value = value.trim();
        if value.is_empty() {
            continue;
        }
        match key.as_str() {
            "domain" => fields.domain = Some(value.to_string()),
            "complexity" => fields.complexity = parse_complexity(value),
            "math" => fields.math = parse_bool(value),
            "code" => fields.code = parse_bool(value),
            "route" => fields.route = parse_route(value),
            "justification" => fields.justification = Some(value.to_string()),
            _ => {}
        }
    }
    fields
}

fn parse_complexity(value: &str) -> Option<u8> {
    let digits: String = value.chars().skip_while(|c| !c.is_ascii_digit()).take_while(|c| c.is_ascii_digit()).collect();
    let n: u8 = digits.parse().ok()?;
    Some(n.clamp(1, 5))
}

fn parse_bool(value: &str) -> Option<bool> {
    match value.trim().to_ascii_lowercase().as_str() {
        "true" | "yes" => Some(true),
        "false" | "no" => Some(false),
        _ => None,
    }
}

fn parse_route(value: &str) -> Option<SupraRoute> {
    let value = value.to_ascii_lowercase();
    // Value is typically "<size> model"; match on the size word.
    for word in value.split_whitespace() {
        match word {
            "small" => return Some(SupraRoute::Small),
            "medium" => return Some(SupraRoute::Medium),
            "big" | "large" => return Some(SupraRoute::Big),
            _ => {}
        }
    }
    None
}

/// Map parsed Supra fields into a `route-decision.v1` (pure; no model access).
/// Policy floors apply afterwards; the backend never sees stage floors.
pub fn interpret_supra(
    raw: &str,
    input: &RouteInput,
    backend_model: &str,
) -> RouteDecision {
    let fields = parse_supra_output(raw);
    let Some(route) = fields.route else {
        return RouteDecision::fail_closed("supra", backend_model, "unparseable_route_field");
    };

    let mut reasons = Vec::new();

    let complexity = fields.complexity.unwrap_or_else(|| {
        reasons.push("missing_complexity_default_3".to_string());
        3
    });

    let class = match (route, complexity) {
        (SupraRoute::Small, _) => RouteClass::Utility,
        (SupraRoute::Medium, _) => RouteClass::BalancedCoder,
        (SupraRoute::Big, c) if c <= 3 => RouteClass::FrontierCoder,
        (SupraRoute::Big, _) => RouteClass::FrontierReasoner,
    };

    // Supra cannot produce a task kind; use the stage default and say so.
    let (task_kind, stage_recognized) = stage_default_task_kind(&input.stage);
    reasons.push("stage_default_task_kind".to_string());
    if !stage_recognized {
        reasons.push(format!("unknown_stage:{}", input.stage.trim()));
    }
    if let Some(justification) = &fields.justification {
        reasons.push(format!("supra: {justification}"));
    }

    // Confidence: 0.8 if all six fields parsed, 0.5 otherwise (route present).
    let fully_parsed = fields.domain.is_some()
        && fields.complexity.is_some()
        && fields.math.is_some()
        && fields.code.is_some()
        && fields.justification.is_some();
    let confidence = if fully_parsed { 0.8 } else { 0.5 };

    RouteDecision {
        schema: ROUTE_DECISION_SCHEMA.to_string(),
        backend: "supra".to_string(),
        backend_model: backend_model.to_string(),
        task_kind: Some(task_kind),
        route: Some(class),
        review_route: Some(RouteClass::AdversarialReviewer),
        reasoning_demand: Some(complexity),
        uncertainty: Some(3),
        confidence,
        reasons: bound_reasons(reasons),
        valid: true,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::schema::TaskKind;

    const MODEL: &str = "SupraLabs/Supra-Router-51M@test";

    fn input(stage: &str) -> RouteInput {
        let mut i = RouteInput::adhoc("task");
        i.stage = stage.to_string();
        i
    }

    #[test]
    fn parses_readme_example_shape() {
        let raw = "Domain: Software Engineering | Complexity: 4 | Math: false | Code: true | Route: big model | Justification: cross-cutting change";
        let d = interpret_supra(raw, &input("implementation"), MODEL);
        assert!(d.valid);
        assert_eq!(d.route, Some(RouteClass::FrontierReasoner)); // big + complexity>=4
        assert_eq!(d.task_kind, Some(TaskKind::LocalizedImplementation));
        assert_eq!(d.reasoning_demand, Some(4));
        assert_eq!(d.confidence, 0.8);
        assert!(d.reasons.iter().any(|r| r == "stage_default_task_kind"));
    }

    #[test]
    fn big_route_low_complexity_maps_to_frontier_coder() {
        let raw = "Domain: SE | Complexity: 2 | Math: false | Code: true | Route: big model | Justification: j";
        let d = interpret_supra(raw, &input("implementation"), MODEL);
        assert_eq!(d.route, Some(RouteClass::FrontierCoder));
    }

    #[test]
    fn small_and_medium_routes_map_by_size() {
        for (size, class) in [("small", RouteClass::Utility), ("medium", RouteClass::BalancedCoder)] {
            let raw = format!("Domain: d | Complexity: 5 | Math: no | Code: yes | Route: {size} model | Justification: j");
            let d = interpret_supra(&raw, &input("verification"), MODEL);
            assert_eq!(d.route, Some(class), "{size}");
        }
    }

    #[test]
    fn missing_justification_halves_confidence() {
        let raw = "Domain: d | Complexity: 3 | Math: false | Code: true | Route: medium model";
        let d = interpret_supra(raw, &input("implementation"), MODEL);
        assert!(d.valid);
        assert_eq!(d.confidence, 0.5);
    }

    #[test]
    fn missing_route_fails_closed() {
        let raw = "Domain: d | Complexity: 3 | Math: false | Code: true | Justification: j";
        let d = interpret_supra(raw, &input("implementation"), MODEL);
        assert!(!d.valid);
        assert!(d.route.is_none());
        assert_eq!(d.reasons, vec!["unparseable_route_field".to_string()]);
    }

    #[test]
    fn fuzz_garbage_never_panics_and_fails_closed() {
        let cases = [
            "",
            "   \n\n | | | :::",
            "Route:",
            "Route: gigantic model",
            "complexity: banana | route: | math: perhaps",
            "{\"route\": \"big\"}",
            "ROUTE ROUTE ROUTE",
            "Domain: | Complexity: | Math: | Code: | Route: | Justification:",
            "\u{0000}\u{FFFD}Route\u{0000}: big",
        ];
        for raw in cases {
            let d = interpret_supra(raw, &input("implementation"), MODEL);
            assert!(!d.valid, "expected fail-closed for {raw:?}");
        }
    }

    #[test]
    fn tolerates_case_and_newline_separation() {
        let raw = "DOMAIN: d\nCOMPLEXITY:  5\nMATH: TRUE\nCODE: FALSE\nROUTE:  Big Model\nJUSTIFICATION: j";
        let d = interpret_supra(raw, &input("review"), MODEL);
        assert!(d.valid);
        assert_eq!(d.route, Some(RouteClass::FrontierReasoner));
        assert_eq!(d.task_kind, Some(TaskKind::AdversarialReview));
    }

    #[test]
    fn complexity_is_clamped_to_1_to_5() {
        let raw = "Domain: d | Complexity: 9 | Math: no | Code: yes | Route: big model | Justification: j";
        let d = interpret_supra(raw, &input("implementation"), MODEL);
        assert_eq!(d.reasoning_demand, Some(5));
    }

    #[test]
    fn unknown_stage_defaults_with_reason() {
        let raw = "Domain: d | Complexity: 1 | Math: no | Code: yes | Route: small model | Justification: j";
        let d = interpret_supra(raw, &input("mystery"), MODEL);
        assert!(d.valid);
        assert_eq!(d.task_kind, Some(TaskKind::LocalizedImplementation));
        assert!(d.reasons.iter().any(|r| r.starts_with("unknown_stage:")));
    }
}
