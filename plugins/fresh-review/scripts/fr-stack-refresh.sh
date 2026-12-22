#!/usr/bin/env bash

set -u

RUN_DIR="${1:?usage: fr-stack-refresh.sh <RUN_DIR>}"
# shellcheck disable=SC1090,SC1091
. "$RUN_DIR/state.env"
cd "$REPO_ROOT" || exit 1

CHANGED=""
FAILED=""

refresh() {
  local number="$1" directory="$RUN_DIR/stack/pr-$1" base head patch
  patch="$directory/packet/diff.patch"
  base="$(gh pr view "$number" --json baseRefName -q .baseRefName)" && [ -n "$base" ] || return 1
  git fetch --quiet origin "+refs/heads/$base:refs/remotes/origin/$base" || return 1
  git fetch --quiet origin "pull/$number/head" || return 1
  head="$(git rev-parse FETCH_HEAD)" || return 1
  git diff "origin/$base...$head" > "$patch.new" || { rm -f "$patch.new"; return 1; }
  if [ "$head" = "$(. "$directory/state.env"; echo "$CHECKPOINT_SHA")" ] && cmp -s "$patch.new" "$patch"; then
    rm -f "$patch.new"
    return 0
  fi
  mv "$patch.new" "$patch"
  printf "CHECKPOINT_SHA='%s'\n" "$head" >> "$directory/state.env"
  CHANGED="$CHANGED $number"
}

while IFS=$'\t' read -r _ number _; do
  refresh "$number" < /dev/null 2>/dev/null || FAILED="$FAILED $number"
done < "$RUN_DIR/stack/status.tsv"

CHANGED="${CHANGED# }"
FAILED="${FAILED# }"
printf '%s\n' "=== FRESH-REVIEW STACK REFRESH ===" "CHANGED: ${CHANGED:-none}" "FAILED: ${FAILED:-none}" "=== END ==="
