---
name: efficient-orchestration
description: "Run this task with your current model orchestrating while cheaper subagents do the token-heavy research, coding, and testing. Use for work that is large, parallelizable, or token-hungry (broad repo scans, long logs, wide test or browser passes, repetitive edits), or when the user asks to conserve usage limits. Skip it for small, sequential, or judgment-dense tasks."
---

# Efficient Orchestration

Use your harness's subagent mechanism if it has one (e.g. Claude Code's Task tool, Antigravity subagents); otherwise spawn your own CLI non-interactively per slice with an explicit model (e.g. `codex exec -m <model> "<handoff>"`).

## Tiers

Order the models your harness can run from cheapest to most capable (e.g. on Claude: `Haiku < Sonnet < Opus < Fable`; elsewhere, check a models command or settings panel). You orchestrate from your tier and delegate *down* the ladder; never spend a higher tier than the work justifies.

## Split the work

**Keep on your model:** decomposition, architecture/risk tradeoffs, complex implementation (intricate refactors, multi-file features, subtle bugs), resolving conflicting reports, integration and final review, and any blocker your next step depends on.

**Delegate:** repo scans and search, docs/prior-art extraction, test and browser passes, log reduction, failure clustering, narrow theory-specific debugging, and bounded patches or mechanical edits with clear file ownership.

**Your own token discipline:** search and size-check before reading; read by range, never dump whole files or logs; use `grep`/`sed`/`awk`/`jq`/`head` for inspection and mechanical transforms; batch independent searches in one message; report findings as summaries with `file:line` refs.

## Pick each subagent's model

By task difficulty, not task type, and never above your own tier:

- **Cheapest tier:** mechanical, high-volume, low-judgment work: search sweeps, inventory, log reduction, simple edits.
- **Mid tier (default):** focused research, routine or narrow patches, test runs, straightforward debugging.
- **Your tier:** complex work delegated for parallelism or context isolation, not savings: intricate refactors, multi-file features, subtle bugs, design exploration.

Start at the cheapest tier that can plausibly succeed; after two failures at a tier, escalate one tier or take the work back; never a third retry at the same tier.

Pin an explicit model on every spawn, preferring your harness's stable aliases (Claude's `haiku`/`sonnet`/`opus`; check your own tool's model list for equivalents) over dated full IDs, since aliases survive model rotations while pinned IDs hard-fail. Don't assume built-in subagents are cheap: some harnesses default them to inheriting your main-session model, so read the agent definitions and set a per-invocation model where they do. On Claude Code, the built-in Explore/Plan/general-purpose agents inherit, and a user-level `Explore` agent with `model: haiku` catches the spontaneous searches you don't route. Where the harness supports per-agent reasoning effort, run cheap-tier recon and mechanical work at low effort, but give coding slices at least medium: at low, current Claude Sonnet is more likely to report a change done without running anything that exercises it. Effort is also a lever in its own right: levels are recalibrated per model, and a new model at a lower level often matches its predecessor at a higher one (current Opus at `low` comes close to the previous Opus at `high` on coding; current Sonnet at `medium` beats the previous Sonnet at `high`), so for a bounded coding slice, your tier at low effort can beat a cheaper tier at default effort.

## Run it

1. Name the token risk: big search, long logs, broad docs, or repetitive edits.
2. Split independent slices into parallel subagents; keep coupled or blocking work local.
3. Write each handoff as if the subagent has no chat context: repo path, exact objective, in/out-of-scope files, verification commands, success criteria, a time budget in seconds when you can estimate one, and the return format (findings, `file:line` refs, commands run, diffs, failures, uncertainty). Agents pace to the budget and usually finish early, so set it somewhat above the time you want; with no sensible estimate, say that time matters and the earlier a correct result arrives, the better. The budget is advisory, so keep your own hard timeout.
4. For any handoff that changes code, require the output of a real check that exercises the change (tests, type-checker, build, or the changed command). A syntax-only check or a check that failed to start doesn't count; if the project's dependencies are missing, install them with its package manager. If no real check can run, the subagent says which one it skipped and why instead of reporting done.
5. Tell subagents to stop and report instead of improvising when live code contradicts the handoff, a verification command fails twice after a fix, the work needs out-of-scope files, or a claim lacks concrete evidence.
6. Decide at the orchestration layer: compare, resolve conflicts, choose the path, review the final diff.

## Usage limits

- On pay-per-token APIs, cheaper tiers cut real dollars. On subscriptions, each subagent rebuilds context whose findings flow back into yours, so total tokens can rise while the binding quota falls; the durable wins there are bucket arbitrage (e.g. Claude's separate Sonnet-only weekly allowance, while the frontier tier drains the shared bucket fastest), wall-clock parallelism, and a lean main context.
- Delegate in bounded waves (~3 parallel); between waves read the harness's own quota, never a third-party estimator (log-based tools such as ccusage guess spend and never see the real limit). Claude Code: the statusline JSON carries `rate_limits.five_hour.used_percentage`, `rate_limits.seven_day.used_percentage`, and `resets_at`; have the statusline script tee `.rate_limits` to `~/.claude/rate_limits.json` and read that file. Codex: the newest `~/.codex/sessions/**/*.jsonl` logs `rate_limits.primary.used_percent` (5h) and `secondary.used_percent` (weekly). Copilot: `gh api /copilot_internal/user --jq .quota_snapshots.premium_interactions`. Elsewhere treat the first rate-limit error as the cap. Stop launching once any usage window nears ~95%; let in-flight work finish.
- For long unattended runs, pause at the cap and resume when it clears: finish the wave, then use the harness's scheduled-wakeup primitive, chaining wakeups of ≤3600s until the window clears, never busy-waiting with `sleep`. If no such primitive exists, write a self-contained resume prompt to a handoff file (remaining plan, the 95% rule, the exact usage source and its last reading, subagent handoffs) and tell the user to relaunch with it. On resume, re-read the usage source: a `resets_at` later than the recorded one, not elapsed wall-clock, proves rollover. Tell the user which window tripped, the observed %, the next check time, and the outstanding work.

## Vet results

Reports are leads, not facts. Before acting on a high-impact finding, open the lines it cites. Before claiming done, review the final diff and settle any disagreement between subagents yourself.

Where a test, build, or type-check exercises the change, its output is the verification; don't pay for a second opinion on it. A fresh-context verifier on your tier is worth its cost when being wrong is expensive and no such check covers the claim: security or data-loss risk, behavior no test reaches, or slices from several workers that interact. Ask it to refute the claim (drive the affected flow, probe edge cases) and to report without fixing.

**A subagent can finish without reporting.** Going idle is not the same as returning findings: an agent may signal it is done and hand back nothing. Treat a silent completion as one failure, not as an empty result: ask for the report once, naming the format you expected and telling it to state which objectives it did *not* finish rather than padding. If the second attempt is also silent, take the work back rather than spawning a replacement; a task cheap enough to delegate is usually cheap enough to run inline, and you have already spent the delegation's wall-clock twice. Never treat silence as "nothing found"; that reads as a clean result when nothing was actually checked.

## Guardrails

- Don't delegate a blocker your next step needs.
- Don't let two subagents edit the same files, and don't implement slices workers own; coordination plus duplicated implementation costs more than either alone.
- Enforce read-only roles (recon, review, verification) by tool allowlist where the harness supports it, not prompt text.
- Route security-sensitive work (authn/authz, secrets, crypto, hardening) to a capable non-frontier tier; frontier safety classifiers can refuse benign defensive work mid-task.
- If the task is tiny, doesn't parallelize, or needs delicate judgment throughout, skip the ceremony and do it yourself.
