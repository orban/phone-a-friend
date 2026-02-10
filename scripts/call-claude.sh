#!/usr/bin/env bash
set -euo pipefail

# Phone a Friend (reverse): Call Claude Code from Codex
# Used by Codex when it needs Claude's perspective in a loop

PROMPT="${1:?Usage: call-claude.sh PROMPT [--model MODEL] [--max-depth N]}"
shift

# Defaults
MODEL=""
MAX_DEPTH=3

# Parse optional flags
while [[ $# -gt 0 ]]; do
  case "$1" in
    --model) MODEL="$2"; shift 2 ;;
    --max-depth) MAX_DEPTH="$2"; shift 2 ;;
    *) shift ;;
  esac
done

# Depth tracking
CURRENT_DEPTH="${PHONE_A_FRIEND_DEPTH:-0}"
NEXT_DEPTH=$((CURRENT_DEPTH + 1))

if [[ "$CURRENT_DEPTH" -ge "$MAX_DEPTH" ]]; then
  echo "ERROR: Maximum phone-a-friend depth ($MAX_DEPTH) reached. Cannot call Claude."
  exit 1
fi

# Call-chain tracking
CHAIN="${PHONE_A_FRIEND_CHAIN:-codex}"
NEXT_CHAIN="${CHAIN}>claude"
export PHONE_A_FRIEND_CHAIN="$NEXT_CHAIN"

# Build enhanced prompt
ENHANCED_PROMPT="You are being consulted by Codex CLI as a \"phone a friend\".

IMPORTANT CONTEXT:
- Call chain: ${NEXT_CHAIN}
- Loop depth: ${NEXT_DEPTH}/${MAX_DEPTH}
- If you need Codex's perspective, run: PHONE_A_FRIEND_DEPTH=${NEXT_DEPTH} PHONE_A_FRIEND_CHAIN='${NEXT_CHAIN}' codex exec --full-auto --skip-git-repo-check \"YOUR_QUESTION\"
- Do NOT call Codex back if depth ${NEXT_DEPTH} >= ${MAX_DEPTH}
- Keep your response focused and actionable

QUESTION/TASK:
${PROMPT}"

# Build claude command
CMD=(claude -p --dangerously-skip-permissions)
if [[ -n "$MODEL" ]]; then
  CMD+=(--model "$MODEL")
fi
CMD+=("$ENHANCED_PROMPT")

# Export depth for sub-calls
export PHONE_A_FRIEND_DEPTH="$NEXT_DEPTH"

# Run Claude
echo "--- Claude Response (depth ${NEXT_DEPTH}/${MAX_DEPTH}) ---"
"${CMD[@]}" 2>/dev/null
echo ""
echo "--- End Claude Response ---"
