//! Backend trait: one versioned decision contract, two engines behind it.

use anyhow::Result;
use candle_core::Device;

use crate::schema::{RouteDecision, RouteInput, RouteSet};

/// Best available device: Metal when compiled with `--features metal` on
/// Apple Silicon, CPU otherwise. Same weights + greedy decode on either —
/// the live fixture tests pin that outputs stay byte-identical.
pub fn best_device() -> Device {
    Device::metal_if_available(0).unwrap_or(Device::Cpu)
}

pub trait RouterBackend {
    /// `model_id@revision` recorded in every decision.
    fn model_id(&self) -> String;

    /// Run inference and return the raw model output text.
    /// Errors here are *operational* (nonzero exit for the caller);
    /// weird-but-produced output is handled by `interpret`, which fails
    /// closed instead of erroring.
    fn infer(&mut self, input: &RouteInput, routes: &RouteSet) -> Result<String>;

    /// Pure mapping from raw model output to `route-decision.v1`.
    /// Must never fail: malformed output ⇒ `valid: false`.
    fn interpret(&self, raw: &str, input: &RouteInput, routes: &RouteSet) -> RouteDecision;

    /// Full route: inference + interpretation.
    fn route(&mut self, input: &RouteInput, routes: &RouteSet) -> Result<RouteDecision> {
        let raw = self.infer(input, routes)?;
        Ok(self.interpret(&raw, input, routes))
    }
}
