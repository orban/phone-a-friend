#!/usr/bin/env bash
set -euo pipefail

# Phone a Friend (reverse): Call Claude Code from Codex
# Used by Codex when it needs Claude's perspective in a loop

PROMPT="${1:?Usage: call-claude.sh PROMPT [--model MODEL] [--max-depth N] [--timeout S]}"
shift

# Defaults
MODEL=""
MAX_DEPTH="${PHONE_A_FRIEND_MAX_DEPTH:-3}"
TIMEOUT=120

# Parse optional flags
while [[ $# -gt 0 ]]; do
  case "$1" in
    --model) MODEL="$2"; shift 2 ;;
    --max-depth) MAX_DEPTH="$2"; shift 2 ;;
    --timeout) TIMEOUT="$2"; shift 2 ;;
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

# Resolve script directory so we can reference call-codex.sh
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Temp files
RESPONSE_FILE=$(mktemp /tmp/claude-phone-XXXXXX)
ERROR_FILE=$(mktemp /tmp/claude-phone-err-XXXXXX)
trap 'rm -f "$RESPONSE_FILE" "$ERROR_FILE"' EXIT

# Build enhanced prompt — reference call-codex.sh instead of raw codex exec
ENHANCED_PROMPT="You are being consulted by Codex CLI as a \"phone a friend\".

IMPORTANT CONTEXT:
- Call chain: ${NEXT_CHAIN}
- Loop depth: ${NEXT_DEPTH}/${MAX_DEPTH}
- If you need Codex's perspective, run: '${SCRIPT_DIR}/call-codex.sh' \"YOUR_QUESTION\"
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

# Export state for sub-calls
export PHONE_A_FRIEND_DEPTH="$NEXT_DEPTH"
export PHONE_A_FRIEND_MAX_DEPTH="$MAX_DEPTH"
export PHONE_A_FRIEND_CHAIN="$NEXT_CHAIN"

# Run Claude in its own process group
set -m
"${CMD[@]}" >"$RESPONSE_FILE" 2>"$ERROR_FILE" &
CLAUDE_PID=$!

# Wait with timeout
ELAPSED=0
while kill -0 "$CLAUDE_PID" 2>/dev/null; do
  if [[ "$ELAPSED" -ge "$TIMEOUT" ]]; then
    kill -- -"$CLAUDE_PID" 2>/dev/null || kill "$CLAUDE_PID" 2>/dev/null || true
    echo "ERROR: Claude timed out after ${TIMEOUT}s"
    exit 1
  fi
  sleep 1
  ELAPSED=$((ELAPSED + 1))
done

# Capture exit code
CLAUDE_EXIT=0
wait "$CLAUDE_PID" 2>/dev/null || CLAUDE_EXIT=$?

if [[ "$CLAUDE_EXIT" -ne 0 ]]; then
  echo "ERROR: Claude exited with code $CLAUDE_EXIT"
  if [[ -s "$ERROR_FILE" ]]; then
    echo "--- Claude stderr ---"
    tail -20 "$ERROR_FILE"
    echo "--- End stderr ---"
  fi
  exit 1
fi

# Output the response
if [[ -s "$RESPONSE_FILE" ]]; then
  echo "--- Claude Response (depth ${NEXT_DEPTH}/${MAX_DEPTH}, chain: ${NEXT_CHAIN}) ---"
  cat "$RESPONSE_FILE"
  echo ""
  echo "--- End Claude Response ---"
else
  echo "WARNING: Claude returned empty response."
  if [[ -s "$ERROR_FILE" ]]; then
    echo "--- Claude output ---"
    tail -20 "$ERROR_FILE"
    echo "--- End output ---"
  fi
  exit 1
fi
