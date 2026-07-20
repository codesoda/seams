//! SEAMS capability router CLI.
//!
//! Exit-code contract: nonzero is reserved for *operational* errors (bad
//! arguments, unreadable files, model download/inference failure). Malformed
//! *model output* is never an error — it produces a schema-valid
//! `route-decision.v1` with `valid: false` (fail closed) and exit 0.

use anyhow::{Result, bail};
use clap::{Parser, Subcommand, ValueEnum};

use router::arch::{self, ArchBackend};
use router::backend::RouterBackend;
use router::policy;
use router::prompt;
use router::registry::Registry;
use router::schema::{
    BUILTIN_ROUTES_VERSION, ROUTE_DECISION_SCHEMA, ROUTE_INPUT_SCHEMA, RouteInput, RouteSet,
    TAXONOMY_VERSION,
};
use router::supra::{self, SupraBackend};

#[derive(Parser)]
#[command(name = "router", version, about = "SEAMS capability router (issue #11)")]
struct Cli {
    #[command(subcommand)]
    command: Command,
}

#[derive(Clone, Copy, ValueEnum)]
enum BackendKind {
    Supra,
    Arch,
}

#[derive(Subcommand)]
enum Command {
    /// Classify a dispatch and emit a `route-decision.v1` JSON document.
    Route {
        /// Backend to run.
        #[arg(long = "router", value_enum)]
        router: BackendKind,
        /// Route-description JSON file (defaults to the built-in seams-v1 set).
        #[arg(long)]
        routes: Option<String>,
        /// `route-input.v1` JSON file describing the dispatch.
        #[arg(long, conflicts_with = "prompt")]
        input: Option<String>,
        /// Use the Q4_K_M GGUF quantized weights (arch backend only).
        #[arg(long)]
        quantized: bool,
        /// Emit compact single-line JSON (default is pretty-printed).
        #[arg(long)]
        json: bool,
        /// Print the raw model output instead of the decision (debugging and
        /// corpus capture; goldens derive from these).
        #[arg(long, conflicts_with = "json")]
        raw: bool,
        /// Ad-hoc quick form: free-text task description instead of --input.
        #[arg(trailing_var_arg = true)]
        prompt: Vec<String>,
    },
    /// Apply the deterministic policy (floors, escalation, independence,
    /// thinking bump) to a backend decision and emit a route selection.
    Decide {
        /// `route-input.v1` JSON file describing the dispatch.
        #[arg(long)]
        input: String,
        /// `route-decision.v1` JSON file (backend output).
        #[arg(long)]
        decision: String,
        /// `_routing.toml` registry file.
        #[arg(long)]
        registry: String,
        /// Role being dispatched (defaults to the input's agent_role).
        #[arg(long)]
        role: Option<String>,
        /// Author model id, for the reviewer-independence rule.
        #[arg(long)]
        author_model: Option<String>,
        /// Emit compact single-line JSON (default is pretty-printed).
        #[arg(long)]
        json: bool,
    },
    /// Print schema versions, pinned model revisions, and the effective routes.
    Describe {
        /// Route-description JSON file (defaults to the built-in seams-v1 set).
        #[arg(long)]
        routes: Option<String>,
    },
}

fn load_routes(path: Option<&str>) -> Result<RouteSet> {
    let routes: RouteSet = match path {
        Some(path) => serde_json::from_str(&std::fs::read_to_string(path)?)?,
        None => RouteSet::builtin(),
    };
    routes.validate()?;
    Ok(routes)
}

fn main() -> Result<()> {
    let cli = Cli::parse();
    match cli.command {
        Command::Route { router, routes, input, quantized, json, raw, prompt } => {
            let routes = load_routes(routes.as_deref())?;

            let input = match (input, prompt.is_empty()) {
                (Some(path), _) => {
                    let parsed: RouteInput =
                        serde_json::from_str(&std::fs::read_to_string(&path)?)?;
                    parsed.validate()?;
                    parsed
                }
                (None, false) => RouteInput::adhoc(&prompt.join(" ")),
                (None, true) => {
                    bail!("provide --input <file> or an ad-hoc prompt (see --help)")
                }
            };

            if quantized && matches!(router, BackendKind::Supra) {
                bail!("--quantized is only supported by the arch backend");
            }

            let mut backend: Box<dyn RouterBackend> = match router {
                BackendKind::Supra => Box::new(SupraBackend::load()?),
                BackendKind::Arch => Box::new(ArchBackend::load(quantized)?),
            };

            if raw {
                println!("{}", backend.infer(&input, &routes)?);
                return Ok(());
            }

            let decision = backend.route(&input, &routes)?;
            if json {
                println!("{}", serde_json::to_string(&decision)?);
            } else {
                println!("{}", serde_json::to_string_pretty(&decision)?);
            }
            Ok(())
        }
        Command::Decide { input, decision, registry, role, author_model, json } => {
            let input: RouteInput = serde_json::from_str(&std::fs::read_to_string(&input)?)?;
            input.validate()?;
            let decision: router::schema::RouteDecision =
                serde_json::from_str(&std::fs::read_to_string(&decision)?)?;
            let registry = Registry::from_toml(&std::fs::read_to_string(&registry)?)?;
            let role = match role {
                Some(role) => role,
                None if !input.agent_role.trim().is_empty() => input.agent_role.clone(),
                None => bail!("provide --role or an input with agent_role set"),
            };
            let selection =
                policy::decide(&input, &decision, &registry, &role, author_model.as_deref())?;
            if json {
                println!("{}", serde_json::to_string(&selection)?);
            } else {
                println!("{}", serde_json::to_string_pretty(&selection)?);
            }
            Ok(())
        }
        Command::Describe { routes } => {
            let routes = load_routes(routes.as_deref())?;
            let device = if router::backend::best_device().is_metal() {
                "metal"
            } else {
                "cpu"
            };
            let description = serde_json::json!({
                "device": device,
                "schemas": {
                    "route_input": ROUTE_INPUT_SCHEMA,
                    "route_decision": ROUTE_DECISION_SCHEMA,
                    "route_selection": policy::ROUTE_SELECTION_SCHEMA,
                },
                "taxonomy_version": TAXONOMY_VERSION,
                "prompt_version": prompt::PROMPT_VERSION,
                "policy_version": policy::POLICY_VERSION,
                "routes_version": BUILTIN_ROUTES_VERSION,
                "backends": {
                    "supra": {
                        "model": supra::SUPRA_MODEL_ID,
                        "revision": supra::SUPRA_MODEL_REVISION,
                    },
                    "arch": {
                        "model": arch::ARCH_MODEL_ID,
                        "revision": arch::ARCH_MODEL_REVISION,
                        "gguf_repo": arch::ARCH_GGUF_REPO_ID,
                        "gguf_revision": arch::ARCH_GGUF_REVISION,
                        "gguf_file": arch::ARCH_GGUF_FILENAME,
                    },
                },
                "routes": routes,
            });
            println!("{}", serde_json::to_string_pretty(&description)?);
            Ok(())
        }
    }
}
