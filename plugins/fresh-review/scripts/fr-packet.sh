#!/usr/bin/env bash
# fr-packet.sh <RUN_DIR> — Step 4. Materializes the shared diff packet once and
# classifies risk with fr-risk.py.
#
# The orchestrator never sees diff content: everything below reduces the patch to
# integers before printing. Reviewers are handed the packet paths instead.
#
# Output contract (stdout):
#   === FRESH-REVIEW PACKET ===
#   FILES / LINES / INS / DEL / RISK / RISK_REASON / PATH_HITS / BODY_HITS / IAC_HITS / SHIPPED_LINES
#   CODEX_REQUESTED / CODEX_REASON
#   === END ===

set -u

RUN_DIR="${1:?usage: fr-packet.sh <RUN_DIR>}"
STATE="$RUN_DIR/state.env"
# shellcheck disable=SC1090
. "$STATE"

if [ "$REVIEW_SCOPE" = "working" ] && [ "$CHECKPOINT" = "committed" ]; then
  DIFF_CMD="git diff HEAD~1"
fi

PATCH_CMD="${DIFF_CMD/#git diff/git diff --no-color --no-ext-diff --src-prefix=a/ --dst-prefix=b/}"
# shellcheck disable=SC2086
$PATCH_CMD > "$RUN_DIR/packet/diff.patch"
# shellcheck disable=SC2086
$DIFF_CMD --stat > "$RUN_DIR/packet/stat.txt"
# shellcheck disable=SC2086
$DIFF_CMD --name-status > "$RUN_DIR/packet/files.txt"

FILE_COUNT=$(wc -l < "$RUN_DIR/packet/files.txt" | tr -d ' ')
# shellcheck disable=SC2086
SHORTSTAT=$($DIFF_CMD --shortstat)
INS=$(echo "$SHORTSTAT" | grep -oE '[0-9]+ insertion' | grep -oE '[0-9]+' || echo 0)
DEL=$(echo "$SHORTSTAT" | grep -oE '[0-9]+ deletion' | grep -oE '[0-9]+' || echo 0)
[ -z "$INS" ] && INS=0
[ -z "$DEL" ] && DEL=0

LINES=$(grep -cE '^[+-]' "$RUN_DIR/packet/diff.patch" || true)

if CLASSIFIED=$(python3 "$(dirname "${BASH_SOURCE[0]}")/fr-risk.py" "$RUN_DIR/packet/diff.patch"); then
  eval "$CLASSIFIED"
else
  RISK=high RISK_REASON=classifier_failed PATH_HITS=0 BODY_HITS=0 IAC_HITS=0 SHIPPED_LINES=0
fi
if [ "${DELTA:-}" = applied ] && [ "${DELTA_PRIOR_RISK:-}" = high ]; then
  [ "$RISK" = high ] || RISK_REASON=prior_review
  RISK=high
fi

CODEX_REQUESTED="${CODEX_REQUESTED:-0}"
CODEX_REASON="${CODEX_REASON:-none}"
if [ "$RISK" = high ] && [ "$CODEX_REQUESTED" != 1 ]; then
  CODEX_REQUESTED=1
  CODEX_REASON=risk
fi

BEFORE_REV="${DIFF_BASE:-}"
if [ "$REVIEW_SCOPE" = working ]; then
  BEFORE_REV=HEAD
  [ "${CHECKPOINT:-}" = committed ] && BEFORE_REV=HEAD~1
fi
BEFORE_REV=$(git -C "${SOURCE_ROOT:-.}" rev-parse --verify --quiet "${BEFORE_REV:-HEAD}^{commit}" 2>/dev/null || echo "")

{
  echo "SCOPE=$REVIEW_SCOPE"
  echo "DIFF_CMD=$DIFF_CMD"
  echo "BASE=$BASE"
  echo "DIFF_BASE=$DIFF_BASE"
  echo "CHECKPOINT=$CHECKPOINT_SHA"
  echo "RISK=$RISK"
  echo "BEFORE_REV=$BEFORE_REV"
  # Where a reviewer must open source files from. Only ever differs from the
  # user's checkout in pr-remote mode, and there getting it wrong means judging
  # the PR against a different commit's file contents.
  echo "SOURCE_ROOT=$SOURCE_ROOT"
  if [ "${DELTA:-}" = applied ]; then
    echo "DELTA=since-last-review"
    echo "DELTA_PRIOR_HEAD=$DELTA_PRIOR_HEAD"
  fi
} > "$RUN_DIR/packet/scope.txt"

{
  echo "DIFF_CMD='$DIFF_CMD'"
  echo "FILE_COUNT='$FILE_COUNT'"
  echo "LINES='$LINES'"
  echo "INS='$INS'"
  echo "DEL='$DEL'"
  echo "RISK='$RISK'"
  echo "RISK_REASON='$RISK_REASON'"
  echo "CODEX_REQUESTED='$CODEX_REQUESTED'"
  echo "CODEX_REASON='$CODEX_REASON'"
} >> "$STATE"

printf '%s\n' "=== FRESH-REVIEW PACKET ===" \
  "FILES: $FILE_COUNT" \
  "LINES: $LINES" \
  "INS: $INS" \
  "DEL: $DEL" \
  "RISK: $RISK" \
  "RISK_REASON: $RISK_REASON" \
  "PATH_HITS: $PATH_HITS" \
  "BODY_HITS: $BODY_HITS" \
  "IAC_HITS: $IAC_HITS" \
  "SHIPPED_LINES: $SHIPPED_LINES" \
  "CODEX_REQUESTED: $CODEX_REQUESTED" \
  "CODEX_REASON: $CODEX_REASON" \
  "=== END ==="
