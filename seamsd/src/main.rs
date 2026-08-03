use std::process::ExitCode;

#[tokio::main]
async fn main() -> ExitCode {
    match seamsd::cli::run().await {
        Ok(code) => ExitCode::from(code),
        Err(error) => {
            eprintln!("seamsd: {error:#}");
            ExitCode::FAILURE
        }
    }
}
