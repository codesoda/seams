use anyhow::{Context, Result, bail};
use candle_core::{DType, Device, Tensor};
use candle_nn::VarBuilder;
use candle_transformers::models::llama::{Cache, Llama, LlamaConfig, LlamaEosToks};
use hf_hub::{Repo, RepoType, api::sync::Api};
use tokenizers::Tokenizer;

const MODEL_ID: &str = "SupraLabs/Supra-Router-51M";
const MODEL_REVISION: &str = "d65abde567b62ba89fc5d4c689092917df392c5a";
const MAX_NEW_TOKENS: usize = 128;

fn main() -> Result<()> {
    let task = std::env::args().skip(1).collect::<Vec<_>>().join(" ");
    if task.is_empty() {
        bail!("usage: router <prompt>");
    }

    let repo = Api::new()?.repo(Repo::with_revision(
        MODEL_ID.into(),
        RepoType::Model,
        MODEL_REVISION.into(),
    ));

    let config: LlamaConfig = serde_json::from_slice(&std::fs::read(repo.get("config.json")?)?)?;
    let config = config.into_config(false);
    let tokenizer = Tokenizer::from_file(repo.get("tokenizer.json")?)
        .map_err(|error| anyhow::anyhow!("failed to load tokenizer: {error}"))?;
    let weights = repo.get("model.safetensors")?;

    let device = Device::Cpu;
    let dtype = DType::F32;
    let weights = unsafe {
        VarBuilder::from_mmaped_safetensors(&[weights], dtype, &device)
            .context("failed to load model weights")?
    };
    let model = Llama::load(weights, &config)?;
    let mut cache = Cache::new(true, dtype, &config, &device)?;

    // Supra Router expects this exact completion prompt, including the trailing space.
    let prompt = format!("Task: {task}\nAnalysis: ");
    let encoding = tokenizer
        .encode(prompt, true)
        .map_err(|error| anyhow::anyhow!("failed to tokenize prompt: {error}"))?;
    let mut token_ids = encoding.get_ids().to_vec();
    let generated_start = token_ids.len();
    let mut position = 0;

    for step in 0..MAX_NEW_TOKENS {
        let context = if step == 0 {
            &token_ids[..]
        } else {
            &token_ids[token_ids.len() - 1..]
        };
        let input = Tensor::new(context, &device)?.unsqueeze(0)?;
        let logits = model.forward(&input, position, &mut cache)?.squeeze(0)?;
        position += context.len();

        let next = logits.argmax(0)?.to_scalar::<u32>()?;
        let is_eos = matches!(
            config.eos_token_id,
            Some(LlamaEosToks::Single(id)) if id == next
        );
        if is_eos {
            break;
        }
        token_ids.push(next);
    }

    let output = tokenizer
        .decode(&token_ids[generated_start..], true)
        .map_err(|error| anyhow::anyhow!("failed to decode output: {error}"))?;
    println!("{output}");

    Ok(())
}
