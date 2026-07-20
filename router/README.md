# Supra Router CLI

A small Rust CLI that runs [`SupraLabs/Supra-Router-51M`](https://huggingface.co/SupraLabs/Supra-Router-51M) locally with Candle.

## Run

```bash
cargo run --release -- "Implement a concurrent HTTP server in Rust"
```

The first run downloads roughly 100 MB of model files to the Hugging Face cache. Later runs reuse the cached files.

The model emits a routing assessment similar to:

```text
Domain: Software engineering | Complexity: 4 | Math: False | Code: True | Route: big model | Justification: ...
```

## Build

```bash
cargo build --release
./target/release/router "What is the capital of France?"
```

Inference currently uses portable CPU `f32` execution and greedy decoding. The model repository revision is pinned in `src/main.rs` for reproducible behavior.
