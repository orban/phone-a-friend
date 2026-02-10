---
description: "Phone a friend - ask Codex CLI for a second opinion or alternative perspective"
argument-hint: "[QUESTION] [--model MODEL] [--max-depth N]"
allowed-tools: ["Bash(${CLAUDE_PLUGIN_ROOT}/scripts/call-codex.sh:*)", "Bash(cat:*)"]
---

# Phone a Friend: Codex Consultation

You are calling OpenAI's Codex CLI to get a second opinion. Use the helper script to manage the call.

## Instructions

1. Parse the user's arguments. Optional QUESTION, optional flags: `--model MODEL`, `--max-depth N` (default 3).

2. **Build a self-contained prompt for Codex.** Codex has ZERO context from this conversation. You MUST package up the relevant context yourself. Include ALL of the following that are relevant:

   **Always include (automatic context):**
   - A summary of what the user is working on (the task/goal)
   - Your most recent response or analysis (the thing the user likely wants a second opinion on)
   - Any code snippets, file contents, or error messages that were part of the recent exchange

   **If the user provided a QUESTION argument:**
   - Use it as the primary question, but still include the conversation context above

   **If NO question was provided (bare `/phone-a-friend`):**
   - The user wants a second opinion on whatever just happened in the conversation
   - Summarize the recent exchange and ask Codex: "Here's what Claude Code suggested. What's your take? Do you agree, or would you approach this differently?"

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

## Context Packaging Examples

**Bare invocation** (`/phone-a-friend` after discussing a SQL query):
> "Claude Code and a user are working on optimizing a SQL query. Claude suggested adding a composite index on (user_id, created_at). Here's the query: [paste query]. Here's the current schema: [paste schema]. Claude's reasoning was [reasoning]. Do you agree with this approach, or would you do something different?"

**With question** (`/phone-a-friend "is there a better data structure?"`):
> "A user is building a task scheduler. They're currently using a priority queue (min-heap) to manage scheduled tasks. The code looks like: [paste relevant code]. The user wants to know: is there a better data structure for this use case? Context: tasks are added frequently, consumed in priority order, and occasionally cancelled by ID."

## Important

- The prompt MUST be self-contained. Codex cannot see our conversation.
- Include actual code, errors, file contents — not just descriptions of them.
- If the recent conversation involved reading files, include the relevant file contents.
- Do NOT send vague prompts. If you discussed a bug, include the stack trace.
- If Codex's response reveals something you missed, acknowledge it honestly.
