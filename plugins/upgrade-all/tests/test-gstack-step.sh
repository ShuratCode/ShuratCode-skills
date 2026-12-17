#!/usr/bin/env bash
set -uo pipefail

SCRIPT="$(cd "$(dirname "$0")/.." && pwd)/scripts/upgrade-all.sh"
ROOT=$(mktemp -d)
trap 'rm -rf "$ROOT"' EXIT
FAILURES=0

expect() {
  if [[ "$2" == *"$3"* ]]; then echo "  ok    $1"; else echo "  FAIL  $1: expected '$3' in: $2"; FAILURES=$((FAILURES + 1)); fi
}

make_install() {
  export HOME="$ROOT/$1" TMPDIR="$ROOT"
  GS="$HOME/.claude/skills/gstack"
  mkdir -p "$GS/bin" "$GS/gstack" "$GS/docs"
  echo "1.0.0" > "$GS/VERSION"
  echo "original" | tee "$GS/gstack/llms.txt" "$GS/docs/context-bill.md" "$GS/ETHOS.md" > /dev/null
  printf '#!/usr/bin/env bash\n%s\n' "$2" > "$GS/bin/gstack-upgrade"
  chmod +x "$GS/bin/gstack-upgrade"
  git -C "$GS" init -q
  git -C "$GS" add -A
  git -C "$GS" -c user.name=test -c user.email=test@example.com commit -qm init
}

gstack_line() { PATH=/usr/bin:/bin bash "$SCRIPT" | grep '^gstack: '; }
tracked_changes() { git -C "$GS" status --porcelain --untracked-files=no; }

REFUSE_IF_DIRTY='[ -z "$(git status --porcelain --untracked-files=no)" ] || { echo "gstack-upgrade: tracked files changed; nothing was changed (UPGRADE_REFUSED)" >&2; exit 3; }'

make_install upgraded "$REFUSE_IF_DIRTY
echo regenerated > gstack/llms.txt
echo 'gstack-upgrade: upgraded 1.0.0 -> 1.1.0'"
echo regenerated > "$GS/gstack/llms.txt"
expect "generated edits do not block the upgrade" "$(gstack_line)" "UPGRADED — v1.0.0 → v1.1.0"
expect "generated files are clean afterwards" "[$(tracked_changes)]" "[]"
expect "no stash is created" "[$(git -C "$GS" stash list)]" "[]"

make_install edited "$REFUSE_IF_DIRTY"
echo mine > "$GS/ETHOS.md"
expect "a real edit is refused with gstack's reason" "$(gstack_line)" "FAILED — v1.0.0, tracked files changed"
expect "a real edit is kept" "$(cat "$GS/ETHOS.md")" "mine"

make_install busy 'echo "gstack-upgrade: live gstack sessions hold this installation (UPGRADE_BUSY)" >&2; exit 3'
expect "a busy install is skipped" "$(gstack_line)" "SKIPPED — v1.0.0, live gstack sessions"

make_install current 'echo "gstack-upgrade: current 1.0.0"'
expect "a current install is reported" "$(gstack_line)" "CURRENT — v1.0.0"

make_install legacy ''
rm "$GS/bin/gstack-upgrade"
expect "an install without the command is reported" "$(gstack_line)" "FAILED — bin/gstack-upgrade not found"

[ "$FAILURES" -eq 0 ]
