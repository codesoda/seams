//! `_routing.toml` model registry (`seams.routing-config.v1`): capability
//! classes → concrete `(model, thinking)` pairs, per-role fail-closed
//! defaults, deterministic floors, and policy knobs.
//!
//! The registry lives in config, not prompts: onboarding a new model is a
//! registry edit + probe run, never a router or template change.

use std::collections::BTreeMap;

use anyhow::{Context, Result, bail};
use serde::{Deserialize, Serialize};

use crate::schema::RouteClass;

pub const ROUTING_CONFIG_SCHEMA: &str = "seams.routing-config.v1";

/// Thinking-effort ladder (pi-subagents levels), lowest to highest.
pub const THINKING_LEVELS: [&str; 6] = ["off", "minimal", "low", "medium", "high", "xhigh"];

pub fn thinking_rank(level: &str) -> Option<usize> {
    THINKING_LEVELS.iter().position(|l| *l == level)
}

/// Raise a thinking level by one rung (saturating at the top). Never lowers.
pub fn bump_thinking(level: &str) -> &str {
    match thinking_rank(level) {
        Some(rank) => THINKING_LEVELS[(rank + 1).min(THINKING_LEVELS.len() - 1)],
        None => level,
    }
}

/// Cost-ladder rank for escalation and floors. `adversarial_reviewer` is a
/// separate lane, not part of the ladder.
pub fn class_rank(class: RouteClass) -> Option<u8> {
    match class {
        RouteClass::Utility => Some(0),
        RouteClass::BalancedCoder => Some(1),
        RouteClass::FrontierCoder => Some(2),
        RouteClass::FrontierReasoner => Some(3),
        RouteClass::AdversarialReviewer => None,
    }
}

/// Escalate one class up the registry's *declared* `escalates_to` chain
/// (saturating where no target is declared). The reviewer lane never
/// escalates out of itself. Validation guarantees declared chains only go
/// up the ladder, so this can never downgrade.
pub fn escalate(registry: &Registry, class: RouteClass) -> RouteClass {
    match registry.classes.get(&class).and_then(|entry| entry.escalates_to) {
        Some(target) => target,
        None => class,
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Enabled {
    Off,
    Shadow,
    Enforce,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ClassEntry {
    pub model: String,
    pub thinking: String,
    #[serde(default)]
    pub escalates_to: Option<RouteClass>,
    /// Different-family fallback used by the reviewer-independence rule.
    #[serde(default)]
    pub alternate_model: Option<String>,
    /// Cheaper `(model, thinking)` rung *within* this class, used only when
    /// every pressure signal is absent (see policy). Often the same model at
    /// lower effort — measured token-to-complete gaps within one model dwarf
    /// most model swaps at equal capability.
    #[serde(default)]
    pub downshift: Option<Rung>,
    /// Stronger rung. On `adversarial_reviewer` this is the "slightly more
    /// capable reviewer" used when the pair carries risk: cheap/downshifted
    /// writer, tier >= 3, risk flags, or any escalation pressure.
    #[serde(default)]
    pub strong: Option<Rung>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Rung {
    pub model: String,
    pub thinking: String,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct RoleDefault {
    pub model: String,
    pub thinking: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Minimums {
    pub tier3_planning: RouteClass,
    pub tier3_implementation: RouteClass,
    pub review: RouteClass,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Policy {
    pub confidence_floor: f32,
    /// Risk-flag substrings that force effective tier 3.
    pub risk_floors: Vec<String>,
    /// `reasoning_demand >= this` raises thinking one rung within the class.
    pub thinking_bump_at_demand: u8,
    /// `reasoning_demand <= this` (with zero pressure signals) may take the
    /// class's downshift rung. 0 or absent disables downshifting globally.
    #[serde(default)]
    pub downshift_at_demand: u8,
    #[serde(default = "default_true")]
    pub independent_review: bool,
}

fn default_true() -> bool {
    true
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct Enforce {
    #[serde(default)]
    pub roles: Vec<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Registry {
    pub schema: String,
    pub enabled: Enabled,
    pub backend: String,
    pub classes: BTreeMap<RouteClass, ClassEntry>,
    /// Per-role fail-closed defaults; must mirror the role's current
    /// frontmatter `(model, thinking)` exactly (byte-identical kill switch).
    pub defaults: BTreeMap<String, RoleDefault>,
    pub minimums: Minimums,
    pub policy: Policy,
    #[serde(default)]
    pub enforce: Enforce,
}

impl Registry {
    pub fn from_toml(text: &str) -> Result<Registry> {
        let registry: Registry = toml::from_str(text).context("failed to parse routing config")?;
        registry.validate()?;
        Ok(registry)
    }

    pub fn validate(&self) -> Result<()> {
        if self.schema != ROUTING_CONFIG_SCHEMA {
            bail!(
                "unsupported routing config schema {:?} (expected {ROUTING_CONFIG_SCHEMA:?})",
                self.schema
            );
        }
        if !matches!(self.backend.as_str(), "arch" | "supra") {
            bail!("backend must be \"arch\" or \"supra\", got {:?}", self.backend);
        }
        for class in [
            RouteClass::Utility,
            RouteClass::BalancedCoder,
            RouteClass::FrontierCoder,
            RouteClass::FrontierReasoner,
            RouteClass::AdversarialReviewer,
        ] {
            let name = class.as_str();
            let Some(entry) = self.classes.get(&class) else {
                bail!("routing config is missing [classes.{name}]");
            };
            if entry.model.trim().is_empty() {
                bail!("[classes.{name}] has an empty model");
            }
            if thinking_rank(&entry.thinking).is_none() {
                bail!(
                    "[classes.{name}] has unknown thinking level {:?} (expected one of {THINKING_LEVELS:?})",
                    entry.thinking
                );
            }
            if let Some(rung) = &entry.downshift {
                if rung.model.trim().is_empty() {
                    bail!("[classes.{name}] downshift has an empty model");
                }
                let Some(rank) = thinking_rank(&rung.thinking) else {
                    bail!("[classes.{name}] downshift has unknown thinking level {:?}", rung.thinking);
                };
                if rank > thinking_rank(&entry.thinking).unwrap_or(usize::MAX) {
                    bail!("[classes.{name}] downshift thinking must not exceed the class default");
                }
            }
            if let Some(rung) = &entry.strong {
                if rung.model.trim().is_empty() {
                    bail!("[classes.{name}] strong rung has an empty model");
                }
                if thinking_rank(&rung.thinking).is_none() {
                    bail!("[classes.{name}] strong rung has unknown thinking level {:?}", rung.thinking);
                }
            }
            if let Some(target) = entry.escalates_to {
                if !self.classes.contains_key(&target) {
                    bail!("[classes.{name}] escalates_to an undefined class");
                }
                if let (Some(from), Some(to)) = (class_rank(class), class_rank(target))
                    && to <= from {
                        bail!("[classes.{name}] escalates_to must go up the ladder");
                    }
            }
        }
        for (role, default) in &self.defaults {
            if default.model.trim().is_empty() {
                bail!("[defaults.{role}] has an empty model");
            }
            if thinking_rank(&default.thinking).is_none() {
                bail!("[defaults.{role}] has unknown thinking level {:?}", default.thinking);
            }
        }
        for role in &self.enforce.roles {
            if !self.defaults.contains_key(role) {
                bail!("[enforce] role {role:?} has no [defaults.{role}] entry");
            }
        }
        if !(0.0..=1.0).contains(&self.policy.confidence_floor) {
            bail!("confidence_floor must be within 0.0..=1.0");
        }
        Ok(())
    }

    pub fn class(&self, class: RouteClass) -> &ClassEntry {
        self.classes.get(&class).expect("validated registry has all classes")
    }
}

// Serde map keys must be strings; RouteClass serializes as its snake_case
// name, which is exactly what TOML table keys use.
impl RouteClass {
    pub fn as_str(self) -> &'static str {
        match self {
            RouteClass::Utility => "utility",
            RouteClass::BalancedCoder => "balanced_coder",
            RouteClass::FrontierCoder => "frontier_coder",
            RouteClass::FrontierReasoner => "frontier_reasoner",
            RouteClass::AdversarialReviewer => "adversarial_reviewer",
        }
    }
}

/// Provider family of a model id (`"anthropic/claude-x"` → `"anthropic"`).
/// Model-family independence for review is enforced at provider level.
pub fn model_family(model: &str) -> &str {
    model.split('/').next().unwrap_or(model)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn thinking_ladder_bumps_up_and_saturates() {
        assert_eq!(bump_thinking("low"), "medium");
        assert_eq!(bump_thinking("high"), "xhigh");
        assert_eq!(bump_thinking("xhigh"), "xhigh");
        assert_eq!(bump_thinking("unknown"), "unknown");
    }

    #[test]
    fn escalation_follows_declared_chain_and_saturates() {
        let registry = Registry::from_toml(include_str!("../../template/config/_routing.toml"))
            .expect("template registry");
        let mut class = RouteClass::Utility;
        for _ in 0..10 {
            let next = escalate(&registry, class);
            match (class_rank(class), class_rank(next)) {
                (Some(a), Some(b)) => assert!(b >= a),
                _ => panic!("ladder classes only"),
            }
            class = next;
        }
        assert_eq!(class, RouteClass::FrontierReasoner);
        assert_eq!(
            escalate(&registry, RouteClass::AdversarialReviewer),
            RouteClass::AdversarialReviewer
        );
    }

    #[test]
    fn model_family_is_provider_prefix() {
        assert_eq!(model_family("anthropic/claude-fable-5"), "anthropic");
        assert_eq!(model_family("openai-codex/gpt-5.6-sol"), "openai-codex");
        assert_eq!(model_family("bare-model"), "bare-model");
    }
}
