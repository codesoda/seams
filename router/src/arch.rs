//! Arch-Router-1.5B backend: preference-aligned routing over our task
//! varieties (plan Appendix A1/A2).
//!
//! Prompt = exact model-card template — a single user message containing the
//! `<routes>` JSON, the `<conversation>` JSON, and the format instruction —
//! rendered through the Qwen2.5 chat template, greedy decode (temperature 0).
//! Output `{"route": "<name>"}` must exactly match a route name; `"other"` or
//! anything else fails closed.

use anyhow::{Context, Result, anyhow, bail};
use candle_core::quantized::gguf_file;
use candle_core::{DType, Device, Tensor};
use candle_nn::VarBuilder;
use candle_transformers::models::quantized_qwen2::ModelWeights as QuantizedQwen2;
use candle_transformers::models::qwen2::{Config as Qwen2Config, ModelForCausalLM};
use hf_hub::{Repo, RepoType, api::sync::Api};
use serde::{Deserialize, Serialize};
use tokenizers::Tokenizer;

use crate::backend::RouterBackend;
use crate::prompt::render_dispatch_text;
use crate::schema::{
    ROUTE_DECISION_SCHEMA, RouteClass, RouteDecision, RouteInput, RouteSet, TaskKind,
    bound_reasons,
};

pub const ARCH_MODEL_ID: &str = "katanemo/Arch-Router-1.5B";
pub const ARCH_MODEL_REVISION: &str = "5b156890a91b1035a86f82faf1a651debf309009";
pub const ARCH_GGUF_REPO_ID: &str = "katanemo/Arch-Router-1.5B.gguf";
pub const ARCH_GGUF_REVISION: &str = "bd9b1caf68e4b53aa9eee3ee949208f18a053c86";
pub const ARCH_GGUF_FILENAME: &str = "Arch-Router-1.5B-Q4_K_M.gguf";
const MAX_NEW_TOKENS: usize = 64;

// Model-card prompt template (verbatim; recovered 2026-07-20 — the old
// katanemo/archgw prompt-file paths 404, the model card is canonical).
const TASK_INSTRUCTION_PREFIX: &str = "\
You are a helpful assistant designed to find the best suited route.
You are provided with route description within <routes></routes> XML tags:
<routes>
";

const TASK_INSTRUCTION_MIDDLE: &str = "\
</routes>

<conversation>
";

const FORMAT_PROMPT: &str = "\
</conversation>
Your task is to decide which route is best suit with user intent on the conversation in <conversation></conversation> XML tags.  Follow the instruction:
1. If the latest intent from user is irrelevant or user intent is full filled, response with other route {\"route\": \"other\"}.
2. You must analyze the route descriptions and find the best match route for user latest intent.
3. You only response the name of the route that best matches the user's request, use the exact name in the <routes></routes>.
Based on your analysis, provide your response in the following JSON formats if you decide to match any route:
{\"route\": \"route_name\"}";

/// Build the single user-message content: routes JSON + conversation JSON in
/// the model-card template.
pub fn build_user_message(input: &RouteInput, routes: &RouteSet) -> Result<String> {
    #[derive(Serialize)]
    struct Message {
        role: &'static str,
        content: String,
    }
    let routes_json = serde_json::to_string(routes)?;
    let conversation = vec![Message { role: "user", content: render_dispatch_text(input) }];
    Ok(format!(
        "{TASK_INSTRUCTION_PREFIX}{routes_json}\n{TASK_INSTRUCTION_MIDDLE}{}\n{FORMAT_PROMPT}",
        serde_json::to_string(&conversation)?
    ))
}

/// Wrap the user message in the Qwen2.5 chat template (no tools, default
/// system prompt, generation prompt appended) exactly as the checkpoint's
/// `tokenizer_config.json` chat template renders it.
pub fn apply_chat_template(user_message: &str) -> String {
    format!(
        "<|im_start|>system\nYou are Qwen, created by Alibaba Cloud. You are a helpful assistant.<|im_end|>\n<|im_start|>user\n{user_message}<|im_end|>\n<|im_start|>assistant\n"
    )
}

#[derive(Deserialize)]
struct ArchReply {
    route: String,
}

/// Pure mapping from raw Arch output to `route-decision.v1`. Never fails:
/// anything that isn't an exact route-name match fails closed.
pub fn interpret_arch(
    raw: &str,
    _input: &RouteInput,
    routes: &RouteSet,
    backend_model: &str,
) -> RouteDecision {
    let Some(json) = extract_first_json_object(raw) else {
        return RouteDecision::fail_closed("arch", backend_model, "unparseable_output");
    };
    // The pinned checkpoint sometimes emits Python-style single-quoted dicts
    // (observed with the Q4_K_M GGUF: `{'route': 'localized_implementation'}`).
    // Route names never contain quotes, so quote normalization is safe here.
    let reply = serde_json::from_str::<ArchReply>(&json)
        .or_else(|_| serde_json::from_str::<ArchReply>(&json.replace('\'', "\"")));
    let Ok(reply) = reply else {
        return RouteDecision::fail_closed("arch", backend_model, "missing_route_key");
    };
    if reply.route == "other" {
        return RouteDecision::fail_closed("arch", backend_model, "route_other");
    }
    if !routes.contains(&reply.route) {
        return RouteDecision::fail_closed("arch", backend_model, "unknown_route_name");
    }
    // Route names in the route set are validated to be task kinds.
    let Some(task_kind) = TaskKind::from_route_name(&reply.route) else {
        return RouteDecision::fail_closed("arch", backend_model, "unknown_route_name");
    };

    RouteDecision {
        schema: ROUTE_DECISION_SCHEMA.to_string(),
        backend: "arch".to_string(),
        backend_model: backend_model.to_string(),
        task_kind: Some(task_kind),
        route: Some(task_kind.derived_class()),
        review_route: Some(RouteClass::AdversarialReviewer),
        // Arch emits no effort/uncertainty/margin signal in v1: fixed values
        // until constrained-decode margins are added (plan open question 8).
        reasoning_demand: Some(3),
        uncertainty: Some(3),
        confidence: 0.8,
        reasons: bound_reasons(vec![format!("arch_route:{}", reply.route)]),
        valid: true,
    }
}

/// Extract the first balanced `{...}` object from text (the model sometimes
/// pads whitespace; be tolerant of surroundings, strict about content).
fn extract_first_json_object(raw: &str) -> Option<String> {
    const OBJECT_OPEN: char = '{';
    const OBJECT_CLOSE: char = '}';

    let start = raw.find(OBJECT_OPEN)?;
    let mut depth = 0usize;
    let mut in_string = false;
    let mut escaped = false;
    for (offset, ch) in raw[start..].char_indices() {
        if in_string {
            if escaped {
                escaped = false;
            } else if ch == '\\' {
                escaped = true;
            } else if ch == '"' {
                in_string = false;
            }
            continue;
        }
        match ch {
            '"' => in_string = true,
            OBJECT_OPEN => depth += 1,
            OBJECT_CLOSE => {
                depth -= 1;
                if depth == 0 {
                    return Some(raw[start..start + offset + ch.len_utf8()].to_string());
                }
            }
            _ => {}
        }
    }
    None
}

enum ArchModel {
    Full(ModelForCausalLM),
    Quantized(QuantizedQwen2),
}

pub struct ArchBackend {
    model: ArchModel,
    tokenizer: Tokenizer,
    device: Device,
    eos_tokens: Vec<u32>,
    quantized: bool,
}

impl ArchBackend {
    /// Load the pinned checkpoint. `quantized` uses the Q4_K_M GGUF (much
    /// smaller/faster on CPU than the ~3 GB F16 SafeTensors path).
    pub fn load(quantized: bool) -> Result<ArchBackend> {
        let api = Api::new()?;
        let repo = api.repo(Repo::with_revision(
            ARCH_MODEL_ID.into(),
            RepoType::Model,
            ARCH_MODEL_REVISION.into(),
        ));
        let tokenizer = Tokenizer::from_file(repo.get("tokenizer.json")?)
            .map_err(|error| anyhow!("failed to load tokenizer: {error}"))?;
        let device = crate::backend::best_device();

        let model = if quantized {
            let gguf_repo = api.repo(Repo::with_revision(
                ARCH_GGUF_REPO_ID.into(),
                RepoType::Model,
                ARCH_GGUF_REVISION.into(),
            ));
            let path = gguf_repo.get(ARCH_GGUF_FILENAME)?;
            let mut file = std::fs::File::open(&path)?;
            let content = gguf_file::Content::read(&mut file)
                .with_context(|| format!("failed to read GGUF {ARCH_GGUF_FILENAME}"))?;
            ArchModel::Quantized(QuantizedQwen2::from_gguf(content, &mut file, &device)?)
        } else {
            let config: Qwen2Config =
                serde_json::from_slice(&std::fs::read(repo.get("config.json")?)?)?;
            let weights = repo.get("model.safetensors")?;
            let vb = unsafe {
                VarBuilder::from_mmaped_safetensors(&[weights], DType::F32, &device)
                    .context("failed to load model weights")?
            };
            ArchModel::Full(ModelForCausalLM::new(&config, vb)?)
        };

        let mut eos_tokens = Vec::new();
        for token in ["<|im_end|>", "<|endoftext|>"] {
            if let Some(id) = tokenizer.token_to_id(token) {
                eos_tokens.push(id);
            }
        }
        if eos_tokens.is_empty() {
            bail!("tokenizer defines no known EOS tokens");
        }

        Ok(ArchBackend { model, tokenizer, device, eos_tokens, quantized })
    }

    /// Greedy decode of the fully rendered prompt.
    pub fn generate(&mut self, prompt: &str) -> Result<String> {
        let encoding = self
            .tokenizer
            .encode(prompt, false)
            .map_err(|error| anyhow!("failed to tokenize prompt: {error}"))?;
        let mut token_ids = encoding.get_ids().to_vec();
        let generated_start = token_ids.len();
        let mut position = 0;

        match &mut self.model {
            ArchModel::Full(model) => model.clear_kv_cache(),
            ArchModel::Quantized(model) => model.clear_kv_cache(),
        }

        for step in 0..MAX_NEW_TOKENS {
            let context = if step == 0 {
                &token_ids[..]
            } else {
                &token_ids[token_ids.len() - 1..]
            };
            let input = Tensor::new(context, &self.device)?.unsqueeze(0)?;
            let logits = match &mut self.model {
                ArchModel::Full(model) => model.forward(&input, position)?,
                ArchModel::Quantized(model) => model.forward(&input, position)?,
            };
            position += context.len();

            // Both paths return logits for the final position only.
            let logits = logits.squeeze(0)?;
            let logits = if logits.rank() == 2 { logits.get(0)? } else { logits };
            let next = logits.argmax(0)?.to_scalar::<u32>()?;
            if self.eos_tokens.contains(&next) {
                break;
            }
            token_ids.push(next);
        }

        self.tokenizer
            .decode(&token_ids[generated_start..], true)
            .map_err(|error| anyhow!("failed to decode output: {error}"))
    }
}

impl RouterBackend for ArchBackend {
    fn model_id(&self) -> String {
        if self.quantized {
            format!("{ARCH_GGUF_REPO_ID}@{ARCH_GGUF_REVISION}:{ARCH_GGUF_FILENAME}")
        } else {
            format!("{ARCH_MODEL_ID}@{ARCH_MODEL_REVISION}")
        }
    }

    fn infer(&mut self, input: &RouteInput, routes: &RouteSet) -> Result<String> {
        let prompt = apply_chat_template(&build_user_message(input, routes)?);
        self.generate(&prompt)
    }

    fn interpret(&self, raw: &str, input: &RouteInput, routes: &RouteSet) -> RouteDecision {
        interpret_arch(raw, input, routes, &self.model_id())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::schema::RouteSet;

    const MODEL: &str = "katanemo/Arch-Router-1.5B@test";

    fn input() -> RouteInput {
        serde_json::from_str(include_str!(
            "../tests/fixtures/route-input-tier3-implementation.json"
        ))
        .expect("tier3 implementation fixture must parse as RouteInput")
    }

    #[test]
    fn exact_route_name_maps_to_task_kind_and_class() {
        let routes = RouteSet::builtin();
        let d = interpret_arch(
            r#"{"route": "cross_cutting_implementation"}"#,
            &input(),
            &routes,
            MODEL,
        );
        assert!(d.valid);
        assert_eq!(d.task_kind, Some(TaskKind::CrossCuttingImplementation));
        assert_eq!(d.route, Some(RouteClass::FrontierCoder));
        assert_eq!(d.review_route, Some(RouteClass::AdversarialReviewer));
    }

    #[test]
    fn other_route_fails_closed() {
        let d = interpret_arch(r#"{"route": "other"}"#, &input(), &RouteSet::builtin(), MODEL);
        assert!(!d.valid);
        assert_eq!(d.reasons, vec!["route_other".to_string()]);
    }

    #[test]
    fn unknown_route_name_fails_closed() {
        let d = interpret_arch(
            r#"{"route": "quantum_refactoring"}"#,
            &input(),
            &RouteSet::builtin(),
            MODEL,
        );
        assert!(!d.valid);
        assert_eq!(d.reasons, vec!["unknown_route_name".to_string()]);
    }

    #[test]
    fn non_json_output_fails_closed() {
        for raw in ["", "the best route is mechanical_edit", "route: mechanical_edit"] {
            let d = interpret_arch(raw, &input(), &RouteSet::builtin(), MODEL);
            assert!(!d.valid, "{raw:?}");
            assert_eq!(d.reasons, vec!["unparseable_output".to_string()]);
        }
    }

    #[test]
    fn single_quoted_python_style_output_is_accepted() {
        // Observed from the pinned Q4_K_M GGUF checkpoint.
        let d = interpret_arch(
            "{'route': 'localized_implementation'}\n",
            &input(),
            &RouteSet::builtin(),
            MODEL,
        );
        assert!(d.valid);
        assert_eq!(d.task_kind, Some(TaskKind::LocalizedImplementation));
        assert_eq!(d.route, Some(RouteClass::BalancedCoder));
    }

    #[test]
    fn json_without_route_key_fails_closed() {
        let d = interpret_arch(r#"{"path": "mechanical_edit"}"#, &input(), &RouteSet::builtin(), MODEL);
        assert!(!d.valid);
        assert_eq!(d.reasons, vec!["missing_route_key".to_string()]);
    }

    #[test]
    fn tolerates_surrounding_whitespace_and_text() {
        let d = interpret_arch(
            "  \n{\"route\": \"mechanical_edit\"}\n",
            &input(),
            &RouteSet::builtin(),
            MODEL,
        );
        assert!(d.valid);
        assert_eq!(d.task_kind, Some(TaskKind::MechanicalEdit));
        assert_eq!(d.route, Some(RouteClass::Utility));
    }

    #[test]
    fn prompt_matches_model_card_template_golden() {
        let routes = RouteSet::builtin();
        let user = build_user_message(&input(), &routes)
            .expect("builtin route set must render the model-card user message");
        assert!(user.starts_with(
            "You are a helpful assistant designed to find the best suited route.\nYou are provided with route description within <routes></routes> XML tags:\n<routes>\n[{\"name\":\"file_test_discovery\""
        ));
        assert!(user.contains("</routes>\n\n<conversation>\n[{\"role\":\"user\",\"content\":\"Dispatch: implementation step for seam 0007 (attempt 1)."));
        assert!(user.ends_with("{\"route\": \"route_name\"}"));
        let full = apply_chat_template(&user);
        assert!(full.starts_with("<|im_start|>system\nYou are Qwen,"));
        assert!(full.ends_with("<|im_end|>\n<|im_start|>assistant\n"));
    }
}
