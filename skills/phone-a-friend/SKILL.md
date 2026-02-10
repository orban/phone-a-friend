---
name: phone-a-friend
description: Use when needing a second opinion, independent critique, alternative approaches, or verification gate from another model. Composable primitive for other skills — supports explore, critique, and verify modes
---

# Phone a Friend: Cross-Model Consultation

Call Codex CLI for independent analysis. Three modes shape the consultation for different decision points in any workflow.

## Modes

| Mode | Role | Use When | Exit Code |
|------|------|----------|-----------|
| `explore` | Generate alternatives | Before committing to an approach | — |
| `critique` | Find flaws and blind spots | After writing code, before claiming done | — |
| `verify` | Confirm or reject a claim | Gating completion, validating correctness | 0=PASS, 1=FAIL, 2=UNSURE |
| *(none)* | General consultation | Open-ended second opinion | — |

## Core Pattern

```bash
# Explore: widen the solution space before deciding
call-codex.sh "Here are 2 approaches to X. What else should I consider?" --mode explore

# Critique: independent flaw-finding on your work
call-codex.sh "Find bugs in this implementation" --mode critique --input-file /tmp/diff.txt

# Verify: gate completion with pass/fail verdict
call-codex.sh "Is this migration safe for 10M rows?" --mode verify --input-file /tmp/migration.sql
if [[ $? -ne 0 ]]; then echo "Verification failed"; fi

# General: open-ended consultation
call-codex.sh "What's your take on this architecture?"
```

Use `"${CLAUDE_PLUGIN_ROOT}/scripts/call-codex.sh"` when invoked from plugin context.

## How Other Skills Use This

Skills reference phone-a-friend at natural decision points in their markdown:

**code-review** — after primary review:
> Run `call-codex.sh --mode critique` with the diff to get independent flaw-finding. Merge findings with your own, deduplicating.

**test-driven-development** — before writing tests:
> Run `call-codex.sh --mode explore` asking "What edge cases should tests cover for [feature]?" to widen test coverage beyond your blind spots.

**systematic-debugging** — before patching:
> Run `call-codex.sh --mode critique` with your root-cause hypothesis and the stack trace. If Codex disagrees, investigate further before patching.

**verification-before-completion** — as a gate:
> Run `call-codex.sh --mode verify` with the final diff and acceptance criteria. If exit code != 0, do not claim completion.

## Critical Rules

1. **Package context**: Codex has ZERO conversation context. Include code, errors, diffs. Use `--input-file` for large content.
2. **Synthesize, don't relay**: Compare Codex's findings with your own. Deduplicate. Present combined view.
3. **Respect verify verdicts**: If mode is `verify` and verdict is FAIL, do not override it without explaining why.
4. **Depth awareness**: `PHONE_A_FRIEND_DEPTH` env var tracks loop depth. Don't call at max depth.

## Quick Reference

| Flag | Purpose |
|------|---------|
| `--mode` | `explore`, `critique`, `verify`, or omit for general |
| `--input-file FILE` | Attach file contents (diffs, code, logs) |
| `--model MODEL` | Override Codex model |
| `--max-depth N` | Max loop depth (default 3) |
| `--timeout S` | Seconds before kill (default 120) |
| `--working-dir DIR` | Codex working directory |
