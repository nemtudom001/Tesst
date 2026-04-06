#!/usr/bin/env bash
# autodev.sh — Autonomous development loop for Claude Code
#
# Inspired by karpathy/autoresearch. Runs Claude Code in a tight loop:
#   analyze → modify → test → keep/revert → log → repeat
#
# Usage:
#   ./autodev.sh                  # 10 iterations (default)
#   ITERATIONS=25 ./autodev.sh    # custom iteration count
#   ./autodev.sh --help
#
# Requirements:
#   - Claude Code CLI (`claude`) must be on PATH and authenticated
#   - A git repo with program.md describing the goal

set -euo pipefail

# ── Configuration ────────────────────────────────────────────────────────────

ITERATIONS=${ITERATIONS:-10}
LOG_FILE="results.tsv"
CLAUDE_MODEL=${CLAUDE_MODEL:-""}          # leave empty to use CLI default
MAX_TOKENS=${MAX_TOKENS:-8096}

# Tools Claude is allowed to use in each iteration
ALLOWED_TOOLS="Bash,Read,Write,Edit,Glob,Grep,TodoWrite"

# ── Helpers ──────────────────────────────────────────────────────────────────

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
RESET='\033[0m'

separator() {
    echo -e "${CYAN}${BOLD}════════════════════════════════════════════════════════${RESET}"
}

usage() {
    echo "Usage: ITERATIONS=N ./autodev.sh"
    echo ""
    echo "Environment variables:"
    echo "  ITERATIONS      Number of loop iterations (default: 10)"
    echo "  CLAUDE_MODEL    Claude model to use (default: CLI default)"
    echo "  MAX_TOKENS      Max tokens per iteration (default: 8096)"
    echo ""
    echo "Edit program.md to guide what the agent works on."
    exit 0
}

# ── Argument parsing ─────────────────────────────────────────────────────────

for arg in "$@"; do
    case $arg in
        --help|-h) usage ;;
    esac
done

# ── Pre-flight checks ─────────────────────────────────────────────────────────

if ! command -v claude &>/dev/null; then
    echo -e "${RED}Error: 'claude' CLI not found. Install Claude Code and authenticate first.${RESET}"
    exit 1
fi

if [ ! -f "program.md" ]; then
    echo -e "${RED}Error: program.md not found. Run this script from the repo root.${RESET}"
    exit 1
fi

if ! git rev-parse --git-dir &>/dev/null; then
    echo -e "${RED}Error: Not inside a git repository.${RESET}"
    exit 1
fi

# ── Initialise log ────────────────────────────────────────────────────────────

if [ ! -f "$LOG_FILE" ]; then
    echo -e "iter\ttimestamp\tcommit\tduration_s\tstatus\tdescription" > "$LOG_FILE"
    echo -e "${YELLOW}Created $LOG_FILE${RESET}"
fi

# ── Main loop ─────────────────────────────────────────────────────────────────

echo ""
separator
echo -e "  ${BOLD}AutoDev Loop${RESET} — ${ITERATIONS} iterations"
separator
echo -e "  ${YELLOW}⚠  Running with --dangerously-skip-permissions${RESET}"
echo -e "  Claude will execute Bash, edit files, and commit without asking."
echo -e "  Review program.md carefully before starting."
separator
echo ""

KEPT=0
DISCARDED=0

for i in $(seq 1 "$ITERATIONS"); do
    separator
    echo -e "  ${BOLD}Iteration $i / $ITERATIONS${RESET}  $(date '+%H:%M:%S')"
    separator
    echo ""

    START_EPOCH=$(date +%s)
    START_COMMIT=$(git rev-parse HEAD)

    # Build model flag if set
    MODEL_FLAG=""
    if [ -n "$CLAUDE_MODEL" ]; then
        MODEL_FLAG="--model $CLAUDE_MODEL"
    fi

    # ── Run Claude ──────────────────────────────────────────────────────────
    # --dangerously-skip-permissions is required for unattended operation;
    # without it Claude pauses for approval on every tool call.
    CLAUDE_OUTPUT=$(claude \
        --print \
        --dangerously-skip-permissions \
        --allowedTools "$ALLOWED_TOOLS" \
        --max-tokens "$MAX_TOKENS" \
        $MODEL_FLAG \
        "You are in iteration $i of $ITERATIONS of the autodev loop. Follow the instructions in CLAUDE.md exactly. Work toward the goal in program.md. Do not ask the human any questions." \
        2>&1) || true

    echo "$CLAUDE_OUTPUT"

    END_EPOCH=$(date +%s)
    DURATION=$(( END_EPOCH - START_EPOCH ))
    END_COMMIT=$(git rev-parse HEAD)

    # ── Parse status & description from Claude's output ─────────────────────
    STATUS=$(echo "$CLAUDE_OUTPUT" | grep -oP '(?<=STATUS=)\S+' | tail -1 || echo "unknown")
    DESCRIPTION=$(echo "$CLAUDE_OUTPUT" | grep -oP '(?<=DESCRIPTION=).+' | tail -1 || echo "(no description)")

    # Fallback: infer status from whether a new commit was made
    if [ "$STATUS" = "unknown" ]; then
        if [ "$END_COMMIT" != "$START_COMMIT" ]; then
            STATUS="kept"
        else
            STATUS="discarded"
        fi
    fi

    # Ensure discarded iterations are cleanly reverted
    if [ "$STATUS" = "discarded" ] && [ "$END_COMMIT" = "$START_COMMIT" ]; then
        # Claude may not have reverted unstaged changes — do it for safety
        git checkout -- . 2>/dev/null || true
        git clean -fd 2>/dev/null || true
    fi

    # ── Log result ──────────────────────────────────────────────────────────
    echo -e "$i\t$(date -Iseconds)\t${END_COMMIT:0:8}\t$DURATION\t$STATUS\t$DESCRIPTION" >> "$LOG_FILE"

    if [ "$STATUS" = "kept" ]; then
        KEPT=$(( KEPT + 1 ))
        echo -e "\n${GREEN}✔ kept${RESET} — ${DURATION}s — $DESCRIPTION"
    else
        DISCARDED=$(( DISCARDED + 1 ))
        echo -e "\n${RED}✘ discarded${RESET} — ${DURATION}s — $DESCRIPTION"
    fi

    echo ""
done

# ── Summary ───────────────────────────────────────────────────────────────────

separator
echo -e "  ${BOLD}Loop complete${RESET}"
separator
echo ""
echo -e "  Iterations : $ITERATIONS"
echo -e "  Kept       : ${GREEN}$KEPT${RESET}"
echo -e "  Discarded  : ${RED}$DISCARDED${RESET}"
echo -e "  Keep rate  : $(echo "scale=0; $KEPT * 100 / $ITERATIONS" | bc)%"
echo ""
echo -e "  Full history → ${BOLD}$LOG_FILE${RESET}"
echo ""
