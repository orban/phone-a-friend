#!/usr/bin/env bash
set -euo pipefail

# Phone a Friend: Call Codex CLI from Claude Code
# Supports three consultation modes: explore, critique, verify
# Manages depth counting to prevent infinite cc<->codex loops

PROMPT="${1:?Usage: call-codex.sh PROMPT [--mode explore|critique|verify] [--input-file FILE] [--model MODEL] [--max-depth N] [--timeout S] [--working-dir DIR]}"
shift

# Defaults
MODE=""
MODEL=""
INPUT_FILE=""
MAX_DEPTH="${PHONE_A_FRIEND_MAX_DEPTH:-3}"
TIMEOUT=120
WORKING_DIR="$(pwd)"

# Parse optional flags from remaining args
while [[ $# -gt 0 ]]; do
  case "$1" in
    --mode) MODE="$2"; shift 2 ;;
    --model) MODEL="$2"; shift 2 ;;
    --input-file) INPUT_FILE="$2"; shift 2 ;;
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

# Mode-specific role prompts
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
    ROLE_PROMPT="You are being consulted by Claude Code as a \"phone a friend\".
- Keep your response focused and actionable"
    ;;
  *)
    echo "ERROR: Unknown mode '${MODE}'. Use: explore, critique, verify, or omit for general consultation."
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

# Create temp files for response, stderr, and prompt
RESPONSE_FILE=$(mktemp /tmp/codex-phone-XXXXXX)
ERROR_FILE=$(mktemp /tmp/codex-phone-err-XXXXXX)
PROMPT_FILE=$(mktemp /tmp/codex-phone-prompt-XXXXXX)
trap 'rm -f "$RESPONSE_FILE" "$ERROR_FILE" "$PROMPT_FILE"' EXIT

# Write prompt to file to avoid argv limits with large context
cat > "$PROMPT_FILE" <<PROMPT_EOF
${ROLE_PROMPT}

CONTEXT:
- Call chain: ${NEXT_CHAIN}
- Loop depth: ${NEXT_DEPTH}/${MAX_DEPTH}
- If you need Claude Code's perspective, run: '${SCRIPT_DIR}/call-claude.sh' "YOUR_QUESTION"
- Do NOT call Claude back if depth ${NEXT_DEPTH} >= ${MAX_DEPTH}

QUESTION/TASK:
${PROMPT}${CONTEXT_BLOCK}
PROMPT_EOF

# Build codex command — read prompt from stdin via "-"
CMD=(codex exec --full-auto --skip-git-repo-check -C "$WORKING_DIR" -o "$RESPONSE_FILE")
if [[ -n "$MODEL" ]]; then
  CMD+=(-m "$MODEL")
fi
CMD+=("-")

# Export state for any sub-calls Codex might make
export PHONE_A_FRIEND_DEPTH="$NEXT_DEPTH"
export PHONE_A_FRIEND_MAX_DEPTH="$MAX_DEPTH"
export PHONE_A_FRIEND_CHAIN="$NEXT_CHAIN"

# Run Codex in its own process group for clean timeout cleanup
set -m  # enable job control for process groups
"${CMD[@]}" < "$PROMPT_FILE" >"$ERROR_FILE" 2>&1 &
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
  MODE_LABEL="${MODE:+${MODE} }"
  echo "--- Codex ${MODE_LABEL}Response (depth ${NEXT_DEPTH}/${MAX_DEPTH}, chain: ${NEXT_CHAIN}) ---"
  cat "$RESPONSE_FILE"
  echo ""
  echo "--- End Codex Response ---"

  # For verify mode: parse verdict and set exit code
  if [[ "$MODE" == "verify" ]]; then
    # Normalize: uppercase, trim whitespace
    FIRST_LINE=$(head -1 "$RESPONSE_FILE" | tr '[:lower:]' '[:upper:]' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    case "$FIRST_LINE" in
      "VERDICT: PASS"*)  exit 0 ;;
      "VERDICT: FAIL"*)  exit 1 ;;
      "VERDICT: UNSURE"*) exit 2 ;;
      *) echo "WARNING: verify mode but no VERDICT line found (got: $FIRST_LINE)"; exit 2 ;;
    esac
  fi
else
  echo "WARNING: Codex returned empty response."
  if [[ -s "$ERROR_FILE" ]]; then
    echo "--- Codex output ---"
    tail -20 "$ERROR_FILE"
    echo "--- End output ---"
  fi
  exit 1
fi
