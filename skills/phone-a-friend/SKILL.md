---
name: phone-a-friend
description: Use when needing a second opinion from another AI, wanting an alternative perspective on code or architecture, debugging is stuck and a fresh viewpoint would help, or user asks to "phone a friend" or consult Codex
---

# Phone a Friend: Codex CLI Integration

Call OpenAI's Codex CLI from Claude Code for a second opinion. Supports bidirectional cc<->codex loops with depth limiting.

## When to Use

- Need a second opinion on approach, architecture, or debugging
- User explicitly asks to consult Codex or "phone a friend"
- Stuck on a problem and want a fresh perspective
- Want to cross-validate analysis from a different model

## When NOT to Use

- Simple, straightforward tasks
- Already confident in approach and user hasn't asked
- Codex CLI is not installed (`command -v codex`)

## Core Pattern

```bash
# Basic: ask Codex a question
"${CLAUDE_PLUGIN_ROOT}/scripts/call-codex.sh" "SELF_CONTAINED_PROMPT" --working-dir "$(pwd)"

# With specific model
"${CLAUDE_PLUGIN_ROOT}/scripts/call-codex.sh" "PROMPT" --model gpt-5 --working-dir "$(pwd)"

# With custom max loop depth (default 3)
"${CLAUDE_PLUGIN_ROOT}/scripts/call-codex.sh" "PROMPT" --max-depth 5 --working-dir "$(pwd)"
```

If `CLAUDE_PLUGIN_ROOT` is not set, use the scripts directly:
```bash
# Find the script
SCRIPT_DIR="$(dirname "$(find ~/.claude/plugins -name 'call-codex.sh' -path '*/phone-a-friend/*' 2>/dev/null | head -1)")"
"$SCRIPT_DIR/call-codex.sh" "PROMPT" --working-dir "$(pwd)"
```

## Critical Rules

1. **Package conversation context**: Codex has ZERO context from this conversation. YOU must include all relevant context: the task, your recent analysis/response, code snippets, errors, and file contents. When the user invokes with no arguments, they want a second opinion on the most recent exchange — summarize it fully.
2. **Synthesize, don't relay**: After getting Codex's response, compare with your own analysis and present a combined recommendation.
3. **Depth awareness**: The `PHONE_A_FRIEND_DEPTH` env var tracks loop depth. Don't call Codex if at max depth.
4. **Honest synthesis**: If Codex found something you missed, acknowledge it.

## Loop Architecture (cc->codex->cc->codex->cc)

```
Claude Code (depth 0)
  └─ call-codex.sh (depth 1)
       └─ Codex runs call-claude.sh (depth 2)
            └─ Claude runs call-codex.sh (depth 3)
                 └─ MAX DEPTH: stops here
```

All hops go through the helper scripts, which enforce depth/timeout/chain guards.

Each hop increments `PHONE_A_FRIEND_DEPTH`. At max depth, agents respond directly without further calls.

## Quick Reference

| Flag | Purpose |
|------|---------|
| `--model MODEL` | Override Codex model (e.g., gpt-5, o3) |
| `--max-depth N` | Max loop depth (default 3) |
| `--working-dir DIR` | Set Codex working directory |

## Common Mistakes

- Sending vague prompts ("help with the bug") instead of including the actual error and code
- Forgetting that Codex has no conversation context
- Not synthesizing — just relaying Codex's response without your own analysis
- Calling Codex for trivial questions that don't benefit from a second opinion
