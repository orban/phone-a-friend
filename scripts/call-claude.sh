#!/usr/bin/env bash
set -euo pipefail

# Phone a Friend (reverse): Call Claude Code from Codex
# Supports three consultation modes: explore, critique, verify

PROMPT="${1:?Usage: call-claude.sh PROMPT [--mode explore|critique|verify] [--input-file FILE] [--model MODEL] [--max-depth N] [--timeout S]}"
shift

# Defaults
MODE=""
MODEL=""
INPUT_FILE=""
MAX_DEPTH="${PHONE_A_FRIEND_MAX_DEPTH:-3}"
TIMEOUT=120

# Parse optional flags
while [[ $# -gt 0 ]]; do
  case "$1" in
    --mode) MODE="$2"; shift 2 ;;
    --model) MODEL="$2"; shift 2 ;;
    --input-file) INPUT_FILE="$2"; shift 2 ;;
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

# Mode-specific role prompts (same as call-codex.sh)
case "${MODE}" in
  explore)
    ROLE_PROMPT="You are an EXPLORER. Your job is to widen the solution space.
- Generate alternative approaches the caller hasn't considered
- Think orthogonally — what if the framing itself is wrong?
- Propose at least 3 distinct alternatives with tradeoffs
- Don't just agree with the current approach"
    ;;
  critique)
    ROLE_PROMPT="You are a CRITIC. Your job is to find flaws and blind spots.
- Assume the proposed approach has bugs — find them
- Challenge assumptions, not just implementation
- Rate each finding: HIGH (likely breaks), MEDIUM (risky), LOW (nitpick)
- If you find nothing wrong, say so honestly — don't invent problems"
    ;;
  verify)
    ROLE_PROMPT="You are a VERIFIER. Your job is to confirm or reject a claim.
- The caller believes their work is complete/correct. Test that belief.
- Check edge cases, error paths, and unstated assumptions
- IMPORTANT: Your FIRST line of output MUST be exactly one of:
    VERDICT: PASS
    VERDICT: FAIL
    VERDICT: UNSURE
- Then explain your reasoning below the verdict"
    ;;
  "")
    ROLE_PROMPT="You are being consulted by Codex CLI as a \"phone a friend\".
- Keep your response focused and actionable"
    ;;
  *)
    echo "ERROR: Unknown mode '${MODE}'. Use: explore, critique, verify, or omit."
    exit 1
    ;;
esac

# Append input file contents if provided
CONTEXT_BLOCK=""
if [[ -n "$INPUT_FILE" ]]; then
  if [[ ! -f "$INPUT_FILE" ]]; then
    echo "ERROR: Input file not found: $INPUT_FILE"
    exit 1
  fi
  CONTEXT_BLOCK="

ATTACHED CONTEXT (from file):
$(cat "$INPUT_FILE")"
fi

# Temp files
RESPONSE_FILE=$(mktemp /tmp/claude-phone-XXXXXX)
ERROR_FILE=$(mktemp /tmp/claude-phone-err-XXXXXX)
PROMPT_FILE=$(mktemp /tmp/claude-phone-prompt-XXXXXX)
trap 'rm -f "$RESPONSE_FILE" "$ERROR_FILE" "$PROMPT_FILE"' EXIT

# Write prompt to file to avoid argv limits with large context
cat > "$PROMPT_FILE" <<PROMPT_EOF
${ROLE_PROMPT}

CONTEXT:
- Call chain: ${NEXT_CHAIN}
- Loop depth: ${NEXT_DEPTH}/${MAX_DEPTH}
- If you need Codex's perspective, run: '${SCRIPT_DIR}/call-codex.sh' "YOUR_QUESTION"
- Do NOT call Codex back if depth ${NEXT_DEPTH} >= ${MAX_DEPTH}

QUESTION/TASK:
${PROMPT}${CONTEXT_BLOCK}
PROMPT_EOF

# Build claude command — pipe prompt via stdin
CMD=(claude -p --dangerously-skip-permissions)
if [[ -n "$MODEL" ]]; then
  CMD+=(--model "$MODEL")
fi

# Export state for sub-calls
export PHONE_A_FRIEND_DEPTH="$NEXT_DEPTH"
export PHONE_A_FRIEND_MAX_DEPTH="$MAX_DEPTH"
export PHONE_A_FRIEND_CHAIN="$NEXT_CHAIN"

# Run Claude in its own process group — pipe prompt via stdin
set -m
"${CMD[@]}" < "$PROMPT_FILE" >"$RESPONSE_FILE" 2>"$ERROR_FILE" &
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
  MODE_LABEL="${MODE:+${MODE} }"
  echo "--- Claude ${MODE_LABEL}Response (depth ${NEXT_DEPTH}/${MAX_DEPTH}, chain: ${NEXT_CHAIN}) ---"
  cat "$RESPONSE_FILE"
  echo ""
  echo "--- End Claude Response ---"

  # For verify mode: parse verdict and set exit code
  if [[ "$MODE" == "verify" ]]; then
    FIRST_LINE=$(head -1 "$RESPONSE_FILE" | tr '[:lower:]' '[:upper:]' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    case "$FIRST_LINE" in
      "VERDICT: PASS"*)  exit 0 ;;
      "VERDICT: FAIL"*)  exit 1 ;;
      "VERDICT: UNSURE"*) exit 2 ;;
      *) echo "WARNING: verify mode but no VERDICT line found (got: $FIRST_LINE)"; exit 2 ;;
    esac
  fi
else
  echo "WARNING: Claude returned empty response."
  if [[ -s "$ERROR_FILE" ]]; then
    echo "--- Claude output ---"
    tail -20 "$ERROR_FILE"
    echo "--- End output ---"
  fi
  exit 1
fi
