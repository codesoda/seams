//! Supra-Router-51M backend: pinned Candle Llama path (CPU f32, greedy).

use anyhow::{Context, Result, anyhow};
use candle_core::{DType, Device, Tensor};
use candle_nn::VarBuilder;
use candle_transformers::models::llama::{Cache, Config, Llama, LlamaConfig, LlamaEosToks};
use hf_hub::{Repo, RepoType, api::sync::Api};
use tokenizers::Tokenizer;

use crate::backend::RouterBackend;
use crate::prompt::render_dispatch_text;
use crate::schema::{RouteDecision, RouteInput, RouteSet};

pub const SUPRA_MODEL_ID: &str = "SupraLabs/Supra-Router-51M";
pub const SUPRA_MODEL_REVISION: &str = "d65abde567b62ba89fc5d4c689092917df392c5a";
const MAX_NEW_TOKENS: usize = 128;

pub struct SupraBackend {
    model: Llama,
    config: Config,
    tokenizer: Tokenizer,
    device: Device,
    dtype: DType,
}

impl SupraBackend {
    /// Download (if needed) and load the pinned checkpoint. Failures here are
    /// operational errors, not fail-closed decisions.
    pub fn load() -> Result<SupraBackend> {
        let repo = Api::new()?.repo(Repo::with_revision(
            SUPRA_MODEL_ID.into(),
            RepoType::Model,
            SUPRA_MODEL_REVISION.into(),
        ));

        let config: LlamaConfig =
            serde_json::from_slice(&std::fs::read(repo.get("config.json")?)?)?;
        let config = config.into_config(false);
        let tokenizer = Tokenizer::from_file(repo.get("tokenizer.json")?)
            .map_err(|error| anyhow!("failed to load tokenizer: {error}"))?;
        let weights = repo.get("model.safetensors")?;

        let device = crate::backend::best_device();
        let dtype = DType::F32;
        let vb = unsafe {
            VarBuilder::from_mmaped_safetensors(&[weights], dtype, &device)
                .context("failed to load model weights")?
        };
        let model = Llama::load(vb, &config)?;

        Ok(SupraBackend { model, config, tokenizer, device, dtype })
    }

    /// Greedy completion of the Supra prompt for `task`.
    /// The model expects this exact completion prompt, including the trailing
    /// space after "Analysis:".
    pub fn generate(&mut self, task: &str) -> Result<String> {
        let prompt = format!("Task: {task}\nAnalysis: ");
        let encoding = self
            .tokenizer
            .encode(prompt, true)
            .map_err(|error| anyhow!("failed to tokenize prompt: {error}"))?;
        let mut token_ids = encoding.get_ids().to_vec();
        let generated_start = token_ids.len();
        let mut position = 0;
        let mut cache = Cache::new(true, self.dtype, &self.config, &self.device)?;

        for step in 0..MAX_NEW_TOKENS {
            let context = if step == 0 {
                &token_ids[..]
            } else {
                &token_ids[token_ids.len() - 1..]
            };
            let input = Tensor::new(context, &self.device)?.unsqueeze(0)?;
            let logits = self.model.forward(&input, position, &mut cache)?.squeeze(0)?;
            position += context.len();

            let next = logits.argmax(0)?.to_scalar::<u32>()?;
            let is_eos = matches!(
                self.config.eos_token_id,
                Some(LlamaEosToks::Single(id)) if id == next
            );
            if is_eos {
                break;
            }
            token_ids.push(next);
        }

        self.tokenizer
            .decode(&token_ids[generated_start..], true)
            .map_err(|error| anyhow!("failed to decode output: {error}"))
    }
}

impl RouterBackend for SupraBackend {
    fn model_id(&self) -> String {
        format!("{SUPRA_MODEL_ID}@{SUPRA_MODEL_REVISION}")
    }

    fn infer(&mut self, input: &RouteInput, _routes: &RouteSet) -> Result<String> {
        self.generate(&render_dispatch_text(input))
    }

    fn interpret(&self, raw: &str, input: &RouteInput, _routes: &RouteSet) -> RouteDecision {
        crate::parse::interpret_supra(raw, input, &self.model_id())
    }
}
