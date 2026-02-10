---
description: "Phone a friend - ask Codex CLI for a second opinion or alternative perspective"
argument-hint: "QUESTION [--model MODEL] [--max-depth N]"
allowed-tools: ["Bash(${CLAUDE_PLUGIN_ROOT}/scripts/call-codex.sh:*)", "Bash(cat:*)"]
---

# Phone a Friend: Codex Consultation

You are calling OpenAI's Codex CLI to get a second opinion. Use the helper script to manage the call.

## Instructions

1. Parse the user's arguments. The first argument is the QUESTION. Optional flags: `--model MODEL`, `--max-depth N` (default 3).

2. Prepare a clear, self-contained prompt for Codex. Include:
   - The user's question/task
   - Any relevant context from the current conversation (file contents, error messages, code snippets)
   - Be specific — Codex has NO context from this conversation

3. Call Codex using the helper script:

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/call-codex.sh" "YOUR_PREPARED_PROMPT" --working-dir "$(pwd)"
```

Add `--model MODEL` or `--max-depth N` if the user specified them.

4. Read and present Codex's response to the user.

5. Synthesize: Compare Codex's perspective with your own analysis. Highlight:
   - Where you agree
   - Where Codex offers a different/better approach
   - Your recommendation combining both perspectives

## Important

- Make the prompt SELF-CONTAINED. Codex cannot see our conversation.
- Include actual code snippets, error messages, or file contents in the prompt.
- Do NOT send vague prompts like "help with the bug" — include the bug details.
- If Codex's response reveals something you missed, acknowledge it honestly.
