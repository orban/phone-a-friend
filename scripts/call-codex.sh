#!/usr/bin/env bash
set -euo pipefail

# Phone a Friend: Call Codex CLI from Claude Code
# Manages depth counting to prevent infinite cc<->codex loops

PROMPT="${1:?Usage: call-codex.sh PROMPT [--model MODEL] [--max-depth N] [--timeout S] [--working-dir DIR]}"
shift

# Defaults
MODEL=""
MAX_DEPTH="${PHONE_A_FRIEND_MAX_DEPTH:-3}"
TIMEOUT=120
WORKING_DIR="$(pwd)"

# Parse optional flags from remaining args
while [[ $# -gt 0 ]]; do
  case "$1" in
    --model) MODEL="$2"; shift 2 ;;
    --max-depth) MAX_DEPTH="$2"; shift 2 ;;
    --timeout) TIMEOUT="$2"; shift 2 ;;
    --working-dir) WORKING_DIR="$2"; shift 2 ;;
    *) shift ;;
  esac
done

# Depth tracking via environment variable
CURRENT_DEPTH="${PHONE_A_FRIEND_DEPTH:-0}"
NEXT_DEPTH=$((CURRENT_DEPTH + 1))

if [[ "$CURRENT_DEPTH" -ge "$MAX_DEPTH" ]]; then
  echo "ERROR: Maximum phone-a-friend depth ($MAX_DEPTH) reached. Cannot call Codex."
  echo "This prevents infinite cc<->codex loops."
  exit 1
fi

# Call-chain tracking to detect ping-pong patterns
CHAIN="${PHONE_A_FRIEND_CHAIN:-claude}"
NEXT_CHAIN="${CHAIN}>codex"

# Resolve the directory THIS script lives in, so we can reference call-claude.sh
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Create temp files for response and stderr
RESPONSE_FILE=$(mktemp /tmp/codex-phone-XXXXXX)
ERROR_FILE=$(mktemp /tmp/codex-phone-err-XXXXXX)
trap 'rm -f "$RESPONSE_FILE" "$ERROR_FILE"' EXIT

# Build the enhanced prompt — reference call-claude.sh instead of raw claude -p
ENHANCED_PROMPT="You are being consulted by Claude Code as a \"phone a friend\".

IMPORTANT CONTEXT:
- Call chain: ${NEXT_CHAIN}
- Loop depth: ${NEXT_DEPTH}/${MAX_DEPTH}
- If you need Claude Code's perspective, run: '${SCRIPT_DIR}/call-claude.sh' \"YOUR_QUESTION\"
- Do NOT call Claude back if depth ${NEXT_DEPTH} >= ${MAX_DEPTH}
- Keep your response focused and actionable

QUESTION/TASK:
${PROMPT}"

# Build codex command
CMD=(codex exec --full-auto --skip-git-repo-check -C "$WORKING_DIR" -o "$RESPONSE_FILE")
if [[ -n "$MODEL" ]]; then
  CMD+=(-m "$MODEL")
fi
CMD+=("$ENHANCED_PROMPT")

# Export state for any sub-calls Codex might make
export PHONE_A_FRIEND_DEPTH="$NEXT_DEPTH"
export PHONE_A_FRIEND_MAX_DEPTH="$MAX_DEPTH"
export PHONE_A_FRIEND_CHAIN="$NEXT_CHAIN"

# Run Codex in its own process group for clean timeout cleanup
set -m  # enable job control for process groups
"${CMD[@]}" >"$ERROR_FILE" 2>&1 &
CODEX_PID=$!

# Wait with timeout — kill entire process group on timeout
ELAPSED=0
while kill -0 "$CODEX_PID" 2>/dev/null; do
  if [[ "$ELAPSED" -ge "$TIMEOUT" ]]; then
    kill -- -"$CODEX_PID" 2>/dev/null || kill "$CODEX_PID" 2>/dev/null || true
    echo "ERROR: Codex timed out after ${TIMEOUT}s"
    exit 1
  fi
  sleep 1
  ELAPSED=$((ELAPSED + 1))
done

# Capture exit code
CODEX_EXIT=0
wait "$CODEX_PID" 2>/dev/null || CODEX_EXIT=$?

# Handle failures with visible errors
if [[ "$CODEX_EXIT" -ne 0 ]]; then
  echo "ERROR: Codex exited with code $CODEX_EXIT"
  if [[ -s "$ERROR_FILE" ]]; then
    echo "--- Codex stderr ---"
    tail -20 "$ERROR_FILE"
    echo "--- End stderr ---"
  fi
  exit 1
fi

# Output the response
if [[ -s "$RESPONSE_FILE" ]]; then
  echo "--- Codex Response (depth ${NEXT_DEPTH}/${MAX_DEPTH}, chain: ${NEXT_CHAIN}) ---"
  cat "$RESPONSE_FILE"
  echo ""
  echo "--- End Codex Response ---"
else
  echo "WARNING: Codex returned empty response."
  if [[ -s "$ERROR_FILE" ]]; then
    echo "--- Codex output ---"
    tail -20 "$ERROR_FILE"
    echo "--- End output ---"
  fi
  exit 1
fi
