//! Live-model tests: run the *pinned* checkpoints locally and verify their
//! raw outputs still match the committed fixtures the golden tests pin
//! against. This closes the loop between "parser behavior is pinned in CI"
//! and "the fixtures actually reflect what the pinned revisions produce".
//!
//! All tests are `#[ignore]`d so CI (no network, no model downloads) skips
//! them. Run locally with:
//!
//!   cargo test --release -- --ignored
//!
//! First run downloads the Supra SafeTensors (~104 MB) and the Arch Q4_K_M
//! GGUF (~1 GB) into the Hugging Face cache. Greedy decode on pinned
//! revisions is deterministic on a given machine; a diff here means either
//! the cache is corrupt or the fixtures no longer match the pinned models —
//! both worth failing loudly over.

use std::collections::BTreeMap;
use std::path::Path;

use router::backend::RouterBackend;
use router::schema::{RouteInput, RouteSet};

fn read(path: &str) -> String {
    std::fs::read_to_string(Path::new(path)).unwrap_or_else(|e| panic!("{path}: {e}"))
}

#[test]
#[ignore = "runs the real Supra checkpoint; not for CI"]
fn live_supra_corpus_matches_recorded_fixtures() {
    let prompts: BTreeMap<String, String> =
        serde_json::from_str(&read("tests/fixtures/supra-corpus-prompts.json")).unwrap();
    assert_eq!(prompts.len(), 30);

    let routes = RouteSet::builtin();
    let mut backend = router::supra::SupraBackend::load().expect("supra load");
    let mut diffs = Vec::new();
    for (name, prompt) in prompts {
        // Must mirror exactly how the corpus was captured:
        // `router route --router supra --raw "<prompt>"` (ad-hoc quick form).
        let input = RouteInput::adhoc(&prompt);
        let live = backend.infer(&input, &routes).expect("supra inference");
        let recorded = read(&format!("tests/fixtures/supra-corpus/{name}.txt"));
        if live.trim_end() != recorded.trim_end() {
            diffs.push(format!(
                "{name}:\n  recorded: {}\n  live:     {}",
                recorded.trim_end(),
                live.trim_end()
            ));
        }
    }
    assert!(
        diffs.is_empty(),
        "{} corpus fixture(s) no longer match the pinned Supra checkpoint:\n{}",
        diffs.len(),
        diffs.join("\n")
    );
}

#[test]
#[ignore = "runs the real Arch Q4_K_M checkpoint; not for CI"]
fn live_arch_fixture_outputs_match_recorded() {
    let routes = RouteSet::builtin();
    let mut backend = router::arch::ArchBackend::load(true).expect("arch load");
    let mut diffs = Vec::new();
    for name in ["tier3-implementation", "tier1-verification", "discovery"] {
        let input: RouteInput =
            serde_json::from_str(&read(&format!("tests/fixtures/route-input-{name}.json")))
                .unwrap();
        let live = backend.infer(&input, &routes).expect("arch inference");
        let recorded = read(&format!("tests/fixtures/arch-corpus/{name}.txt"));
        if live.trim_end() != recorded.trim_end() {
            diffs.push(format!(
                "{name}:\n  recorded: {}\n  live:     {}",
                recorded.trim_end(),
                live.trim_end()
            ));
        }
    }
    assert!(
        diffs.is_empty(),
        "{} arch fixture(s) no longer match the pinned checkpoint:\n{}",
        diffs.len(),
        diffs.join("\n")
    );
}

#[test]
#[ignore = "runs the real Arch checkpoint end-to-end; not for CI"]
fn live_pipeline_tier3_fixture_selects_frontier_coder() {
    // Full pipeline: arch inference -> decision -> `decide` policy with the
    // shipped template registry. Pins the A5 expected outcome end-to-end.
    let routes = RouteSet::builtin();
    let registry = router::registry::Registry::from_toml(&read("../template/config/_routing.toml"))
        .expect("template registry");
    let input: RouteInput =
        serde_json::from_str(&read("tests/fixtures/route-input-tier3-implementation.json"))
            .unwrap();

    let mut backend = router::arch::ArchBackend::load(true).expect("arch load");
    let decision = backend.route(&input, &routes).expect("arch route");
    assert!(decision.valid, "pinned checkpoint should classify the fixture: {decision:?}");

    let selection =
        router::policy::decide(&input, &decision, &registry, "seam-implementer", None).unwrap();
    assert_eq!(selection.class, Some(router::schema::RouteClass::FrontierCoder));
    assert!(selection.overrides.contains(&"tier_floor".to_string()));
    assert!(!selection.fail_closed);
}
