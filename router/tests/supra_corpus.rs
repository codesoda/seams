//! Golden decision tests over the recorded Supra output corpus
//! (`tests/fixtures/supra-corpus/*.txt`, captured from the pinned checkpoint
//! `SupraLabs/Supra-Router-51M@d65abde` with `router route --router supra --raw`).
//!
//! No model downloads: the corpus is committed raw text, and this test pins
//! how the table-driven parser interprets each file.
//!
//! Regenerate goldens after an intentional parser change with:
//!   UPDATE_GOLDENS=1 cargo test --test supra_corpus

use std::collections::BTreeMap;
use std::path::Path;

use router::parse::interpret_supra;
use router::schema::RouteInput;
use serde::{Deserialize, Serialize};

const GOLDENS_PATH: &str = "tests/fixtures/supra-corpus-goldens.json";
const MODEL: &str = "SupraLabs/Supra-Router-51M@d65abde567b62ba89fc5d4c689092917df392c5a";

#[derive(Debug, PartialEq, Serialize, Deserialize)]
struct Golden {
    valid: bool,
    route: Option<String>,
    task_kind: Option<String>,
    reasoning_demand: Option<u8>,
    confidence: f32,
}

/// Corpus filenames are `<variety>-<n>.txt`; map the variety to the SEAMS
/// stage whose dispatch would carry it, so stage-default task kinds are
/// exercised realistically.
fn stage_for(variety: &str) -> &'static str {
    match variety {
        "file_test_discovery" | "callsite_tracing" => "discovery",
        "mechanical_edit" | "localized_implementation" | "cross_cutting_implementation"
        | "root_cause_debugging" => "implementation",
        "architecture_and_seam_slicing" => "planning",
        "adversarial_review" => "review",
        "command_verification" => "verification",
        "evidence_synthesis" => "reporting",
        other => panic!("unknown corpus variety {other:?}"),
    }
}

fn compute_goldens() -> BTreeMap<String, Golden> {
    let dir = Path::new("tests/fixtures/supra-corpus");
    let mut goldens = BTreeMap::new();
    for entry in std::fs::read_dir(dir).expect("corpus dir must exist") {
        let path = entry.unwrap().path();
        if path.extension().and_then(|e| e.to_str()) != Some("txt") {
            continue;
        }
        let name = path.file_stem().unwrap().to_str().unwrap().to_string();
        let variety = name.rsplit_once('-').map(|(v, _)| v).unwrap_or(&name);
        let raw = std::fs::read_to_string(&path).unwrap();

        let mut input = RouteInput::adhoc("corpus replay");
        input.stage = stage_for(variety).to_string();
        let decision = interpret_supra(&raw, &input, MODEL);

        goldens.insert(
            name,
            Golden {
                valid: decision.valid,
                route: decision.route.map(|r| serde_plain_name(&r)),
                task_kind: decision.task_kind.map(|k| serde_plain_name(&k)),
                reasoning_demand: decision.reasoning_demand,
                confidence: decision.confidence,
            },
        );
    }
    assert!(goldens.len() >= 30, "expected a corpus of >=30 files, found {}", goldens.len());
    goldens
}

fn serde_plain_name<T: Serialize>(value: &T) -> String {
    match serde_json::to_value(value).unwrap() {
        serde_json::Value::String(s) => s,
        other => panic!("expected string, got {other}"),
    }
}

#[test]
fn corpus_goldens_match() {
    let computed = compute_goldens();

    if std::env::var("UPDATE_GOLDENS").is_ok() {
        std::fs::write(GOLDENS_PATH, serde_json::to_string_pretty(&computed).unwrap()).unwrap();
        return;
    }

    let recorded: BTreeMap<String, Golden> =
        serde_json::from_str(&std::fs::read_to_string(GOLDENS_PATH).expect(
            "goldens file missing — run UPDATE_GOLDENS=1 cargo test --test supra_corpus",
        ))
        .unwrap();
    assert_eq!(computed, recorded);
}

#[test]
fn corpus_never_yields_invalid_schema_or_panics() {
    // Every corpus file — parseable or not — must produce a schema-valid
    // decision; invalid parses must fail closed with nulled classification.
    let dir = Path::new("tests/fixtures/supra-corpus");
    for entry in std::fs::read_dir(dir).unwrap() {
        let path = entry.unwrap().path();
        if path.extension().and_then(|e| e.to_str()) != Some("txt") {
            continue;
        }
        let raw = std::fs::read_to_string(&path).unwrap();
        let input = RouteInput::adhoc("corpus replay");
        let decision = interpret_supra(&raw, &input, MODEL);
        assert_eq!(decision.schema, "seams.route-decision.v1");
        if !decision.valid {
            assert!(decision.route.is_none(), "{path:?}");
            assert!(decision.task_kind.is_none(), "{path:?}");
        }
        let json = serde_json::to_string(&decision).unwrap();
        serde_json::from_str::<router::schema::RouteDecision>(&json).unwrap();
    }
}
