//! Golden decision tests over recorded Arch-Router outputs
//! (`tests/fixtures/arch-corpus/*.txt`, captured from the pinned
//! `katanemo/Arch-Router-1.5B.gguf@bd9b1ca` Q4_K_M checkpoint with
//! `router route --router arch --quantized --raw --input <fixture>`).
//!
//! No model downloads: the corpus is committed raw text; each file pairs with
//! the `route-input-<name>.json` fixture it was produced from.

use router::arch::interpret_arch;
use router::schema::{RouteClass, RouteInput, RouteSet, TaskKind};

const MODEL: &str =
    "katanemo/Arch-Router-1.5B.gguf@bd9b1caf68e4b53aa9eee3ee949208f18a053c86:Arch-Router-1.5B-Q4_K_M.gguf";

fn decide(name: &str) -> router::schema::RouteDecision {
    let raw =
        std::fs::read_to_string(format!("tests/fixtures/arch-corpus/{name}.txt")).unwrap();
    let input: RouteInput = serde_json::from_str(
        &std::fs::read_to_string(format!("tests/fixtures/route-input-{name}.json")).unwrap(),
    )
    .unwrap();
    interpret_arch(&raw, &input, &RouteSet::builtin(), MODEL)
}

#[test]
fn tier3_implementation_routes_to_localized_implementation() {
    // Plan Appendix A5: either localized_implementation or
    // cross_cutting_implementation is defensible; the golden pins what the
    // pinned revision actually produced. The Tier 3 floor to frontier_coder
    // is applied later by `router decide` (Phase 2), not by the backend.
    let d = decide("tier3-implementation");
    assert!(d.valid);
    assert_eq!(d.task_kind, Some(TaskKind::LocalizedImplementation));
    assert_eq!(d.route, Some(RouteClass::BalancedCoder));
    assert_eq!(d.review_route, Some(RouteClass::AdversarialReviewer));
}

#[test]
fn tier1_verification_routes_to_command_verification() {
    let d = decide("tier1-verification");
    assert!(d.valid);
    assert_eq!(d.task_kind, Some(TaskKind::CommandVerification));
    assert_eq!(d.route, Some(RouteClass::Utility));
}

#[test]
fn discovery_routes_to_file_test_discovery() {
    let d = decide("discovery");
    assert!(d.valid);
    assert_eq!(d.task_kind, Some(TaskKind::FileTestDiscovery));
    assert_eq!(d.route, Some(RouteClass::Utility));
}
