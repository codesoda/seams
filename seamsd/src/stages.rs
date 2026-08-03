use serde::Serialize;

pub const STAGE_MAPPING: &[(&str, &str)] = &[
    ("scoping", "Planning"),
    ("planning", "Planning"),
    ("plan-review", "Review"),
    ("implementing", "Implementing"),
    ("verifying", "Verifying"),
    ("e2e-verifying", "Verifying"),
    ("reporting", "Shipping"),
    ("report-reviewing", "Shipping"),
    ("merging", "Shipping"),
    ("ci-watching", "Verifying"),
    ("done", "Done"),
];

pub const COLUMNS: &[&str] = &[
    "Planning",
    "Review",
    "Implementing",
    "Verifying",
    "Shipping",
    "Done",
];

#[derive(Debug, Clone, Serialize, PartialEq, Eq)]
pub struct StageDefinition {
    pub stage: &'static str,
    pub column: &'static str,
}

#[derive(Debug, Clone, Serialize, PartialEq, Eq)]
pub struct StageTable {
    pub columns: &'static [&'static str],
    pub stages: Vec<StageDefinition>,
}

pub fn is_canonical(stage: &str) -> bool {
    STAGE_MAPPING
        .iter()
        .any(|(candidate, _)| *candidate == stage)
}

pub fn column_for(stage: &str) -> Option<&'static str> {
    STAGE_MAPPING
        .iter()
        .find_map(|(candidate, column)| (*candidate == stage).then_some(*column))
}

pub fn table() -> StageTable {
    StageTable {
        columns: COLUMNS,
        stages: STAGE_MAPPING
            .iter()
            .map(|(stage, column)| StageDefinition { stage, column })
            .collect(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn every_stage_maps_to_a_declared_column() {
        assert_eq!(STAGE_MAPPING.len(), 11);
        for (stage, column) in STAGE_MAPPING {
            assert!(is_canonical(stage));
            assert!(COLUMNS.contains(column));
            assert_eq!(column_for(stage), Some(*column));
        }
    }
}
