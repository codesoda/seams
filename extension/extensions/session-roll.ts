/**
 * SEAMS session roll.
 *
 * A SEAMS coordinator session is long-lived and gets expensive as it grows:
 * every late turn drags the whole accumulated transcript, and the context is
 * pure overhead because SEAMS keeps its durable state in artifacts, not in the
 * conversation. `seams state` reconstructs everything, so a fresh session is
 * cheap and a long one is not.
 *
 * This extension ends the session at a safe point. `seams work` relaunches it.
 *
 * Trigger, in two independent parts:
 *
 *   arm   - measured context usage crosses a threshold. `ctx.getContextUsage()`
 *           is ground truth from the last assistant usage; the model is never
 *           asked to assess its own context, which it does badly.
 *   fire  - `seams roll-check` says this instant is interruption-free. That is
 *           `stage: handoff` with the PR already open: code committed and
 *           pushed, every specialist for the seam finished, and the only
 *           outstanding work a zero-token CI wait the coordinator already knows
 *           how to recover on a cold start.
 *
 * Arming does not exit. If context fills mid-seam the roll waits for the next
 * handoff, so no gate, no specialist and no uncommitted work is ever cut off.
 *
 * Why a sentinel file rather than an exit code: `ctx.shutdown()` and a human
 * pressing Ctrl+D both exit cleanly, so status cannot carry intent. The
 * supervisor relaunches if and only if this file is present, which means a
 * human quitting always wins.
 */

import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";
import { Type } from "typebox";
import { execFile } from "node:child_process";
import { writeFileSync, mkdirSync } from "node:fs";
import { dirname, join } from "node:path";
import { promisify } from "node:util";

const execFileAsync = promisify(execFile);

/** Percent of the context window that arms a roll. */
const DEFAULT_THRESHOLD = Number(process.env.SEAMS_ROLL_THRESHOLD_PERCENT ?? "65");

interface RollCheck {
	safe: boolean;
	reason: string;
	stage: string;
	seam: string;
	pr: number | null;
	sentinel: string;
}

/**
 * Ask the CLI whether now is a safe moment. Every clause of that predicate is
 * SEAMS semantics with scenario coverage, so it lives there rather than here;
 * this extension stays a trigger. Any failure is treated as "not safe".
 */
async function rollCheck(cwd: string): Promise<RollCheck | null> {
	try {
		const { stdout } = await execFileAsync("seams", ["roll-check", "--json"], {
			cwd,
			timeout: 30_000,
		});
		return JSON.parse(stdout.trim()) as RollCheck;
	} catch (error) {
		// Exit 1 just means "not safe" and still prints the payload on stdout.
		const stdout = (error as { stdout?: string })?.stdout;
		if (stdout) {
			try {
				return JSON.parse(stdout.trim()) as RollCheck;
			} catch {
				/* fall through */
			}
		}
		return null;
	}
}

/** Record the intent, then ask pi to stop. Order matters: if the write fails we
 *  must not exit, or the supervisor would treat a roll as a human quit. */
function requestRoll(cwd: string, check: RollCheck, ctx: ExtensionContext, detail: string): boolean {
	const sentinel = join(cwd, check.sentinel);
	try {
		mkdirSync(dirname(sentinel), { recursive: true });
		writeFileSync(
			sentinel,
			`${JSON.stringify({ reason: check.reason, seam: check.seam, stage: check.stage, pr: check.pr, detail }, null, 2)}\n`,
		);
	} catch (error) {
		ctx.ui.notify(`SEAMS: could not write the roll sentinel, staying in this session (${String(error)})`, "warning");
		return false;
	}
	ctx.ui.notify(`SEAMS: rolling the session — ${detail}. seams work will relaunch.`, "info");
	ctx.shutdown();
	return true;
}

export default function (pi: ExtensionAPI) {
	let armed = false;
	let rolling = false;

	// agent_settled, not turn_end: it fires only when pi will not continue
	// running automatically, so a roll cannot land between a retry, an
	// auto-compaction, or a queued follow-up.
	pi.on("agent_settled", async (_event, ctx) => {
		if (rolling) return;

		if (!armed) {
			const usage = ctx.getContextUsage();
			// percent is null right after compaction, before the next response.
			if (usage?.percent == null || usage.percent < DEFAULT_THRESHOLD) return;
			armed = true;
			ctx.ui.notify(
				`SEAMS: context at ${Math.round(usage.percent)}% — will roll the session at the next seam handoff.`,
				"info",
			);
		}

		const check = await rollCheck(ctx.cwd);
		if (!check?.safe) return;

		rolling = requestRoll(ctx.cwd, check, ctx, `context threshold reached, ${check.reason}`);
	});

	// Manual path for a human who wants the roll now. Bypasses the threshold but
	// never the safety predicate.
	pi.registerCommand("seams-roll", {
		description: "End this SEAMS session at the next safe point so seams work relaunches it",
		handler: async (_args, ctx) => {
			const check = await rollCheck(ctx.cwd);
			if (!check) {
				ctx.ui.notify("SEAMS: roll-check failed; not rolling.", "error");
				return;
			}
			if (!check.safe) {
				ctx.ui.notify(`SEAMS: not a safe point — ${check.reason}`, "warning");
				armed = true;
				return;
			}
			rolling = requestRoll(ctx.cwd, check, ctx, "requested via /seams-roll");
		},
	});

	// Agent escape hatch. The coordinator should not normally need this — the
	// threshold path is automatic — but it lets the coordinator hand off
	// deliberately when it knows it is at a clean point.
	pi.registerTool({
		name: "seams_roll_session",
		label: "Roll SEAMS session",
		description:
			"End this SEAMS coordinator session so `seams work` relaunches it with a fresh context window. " +
			"Only succeeds at an interruption-free point (a pushed seam whose PR is open); otherwise it " +
			"reports why and the session continues. Durable state lives in artifacts, so the replacement " +
			"session resumes from `seams state`.",
		parameters: Type.Object({}),
		async execute(_toolCallId, _params, _signal, _onUpdate, ctx) {
			const check = await rollCheck(ctx.cwd);
			if (!check) {
				return {
					content: [{ type: "text", text: "roll-check could not run; staying in this session." }],
					details: {},
				};
			}
			if (!check.safe) {
				return {
					content: [{ type: "text", text: `Not rolling: ${check.reason}` }],
					details: {},
				};
			}
			const ok = requestRoll(ctx.cwd, check, ctx, "requested by the coordinator");
			rolling = ok || rolling;
			return {
				content: [
					{
						type: "text",
						text: ok
							? `Rolling: ${check.reason}. Finish this response; seams work will relaunch and resume from seams state.`
							: "Could not record the roll request; staying in this session.",
					},
				],
				details: {},
			};
		},
	});
}
