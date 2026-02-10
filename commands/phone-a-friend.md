---
description: "Phone a friend - ask Codex CLI for a second opinion, critique, or verification"
argument-hint: "[QUESTION] [--mode explore|critique|verify] [--input-file FILE] [--model MODEL] [--max-depth N]"
allowed-tools: ["Bash(${CLAUDE_PLUGIN_ROOT}/scripts/call-codex.sh:*)", "Bash(cat:*)", "Write"]
---

# Phone a Friend: Codex Consultation

You are calling OpenAI's Codex CLI. Use the helper script to manage the call.

## Modes

Pick the right mode based on what the user needs:
- **explore**: User wants alternatives or is choosing between approaches. Codex generates orthogonal options.
- **critique**: User wants independent flaw-finding on code or a design. Codex rates findings by severity.
- **verify**: User wants a pass/fail gate. Codex returns VERDICT: PASS/FAIL/UNSURE with exit code 0/1/2.
- *(omit)*: General open-ended consultation.

If the user doesn't specify a mode, infer it:
- "What do you think?" / "Any other approaches?" → `explore`
- "Find bugs" / "What am I missing?" → `critique`
- "Is this correct?" / "Am I done?" → `verify`
- Everything else → omit mode (general)

## Instructions

1. Parse arguments. Optional QUESTION, optional flags: `--mode`, `--input-file FILE`, `--model MODEL`, `--max-depth N`.

2. **Build a self-contained prompt for Codex.** Codex has ZERO context from this conversation. Package up:
   - What the user is working on (task/goal)
   - Your most recent response or analysis
   - Relevant code, errors, diffs, file contents

   **For large content** (diffs, full files): Write the content to a temp file and use `--input-file`:
   ```bash
   # Write context to temp file to avoid shell arg limits
   # Then pass via --input-file
   "${CLAUDE_PLUGIN_ROOT}/scripts/call-codex.sh" "YOUR_QUESTION" --mode critique --input-file /tmp/context.txt --working-dir "$(pwd)"
   ```

   **If NO question was provided (bare `/phone-a-friend`):**
   - Summarize the recent exchange and ask Codex for their take
   - Infer the appropriate mode from conversation context

3. Call Codex:
```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/call-codex.sh" "YOUR_PROMPT" --mode MODE --working-dir "$(pwd)" [--input-file /tmp/context.txt]
```

4. Present Codex's response. Synthesize with your own analysis:
   - Where you agree
   - Where Codex found something you missed
   - Your combined recommendation

5. For `verify` mode: check the exit code. If FAIL (1) or UNSURE (2), flag it clearly.

## Important

- Prompt MUST be self-contained — Codex has no conversation context.
- Use `--input-file` for diffs, large code blocks, or multi-file content.
- If Codex found something you missed, acknowledge it honestly.
