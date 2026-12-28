#!/usr/bin/env bash
set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
SCRIPT="$HERE/../scripts/fr-diagrams.sh"
[ -f "$SCRIPT" ] || { echo "cannot find fr-diagrams.sh next to $HERE"; exit 2; }

PASS=0; FAIL=0
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT

ok()  { printf '  ok   %s\n' "$1"; PASS=$((PASS + 1)); }
bad() { printf '  FAIL %s\n       want %s / got %s\n' "$1" "$2" "$3"; FAIL=$((FAIL + 1)); }

key() { printf '%s\n' "$1" | grep "^$2:" | head -1 | sed "s/^$2: //"; }
want() {
  local got; got="$(key "$1" "$2")"
  [ "$got" = "$3" ] && ok "$4 — $2=$3" || bad "$4" "$2=$3" "$2=$got"
}

FAKE_BIN="$TMP/fakebin"
mkdir -p "$FAKE_BIN"
cat > "$FAKE_BIN/mmdc" <<'EOF'
#!/usr/bin/env bash
[ "${FAKE_MMDC:-ok}" = fail ] && exit 1
while [ $# -gt 0 ]; do
  [ "$1" = -o ] && { echo fake > "$2"; shift; }
  shift
done
EOF
chmod +x "$FAKE_BIN/mmdc"

mkrun() {
  local name="$1"; shift
  local run="$TMP/$name"
  mkdir -p "$run/ui"
  : > "$run/state.env"
  for d in "$@"; do echo "graph LR; A-->B" > "$run/ui/$d.mmd"; done
  echo "$run"
}

run() { PATH="$FAKE_BIN:$PATH" "$@" bash "$SCRIPT" "$RUN"; }

echo "fr-diagrams.sh"

RUN=$(mkrun both before after)
OUT=$(run env)
want "$OUT" RENDERER mermaid "mmdc is the renderer"
want "$OUT" DIAGRAM_before mermaid "before renders with mmdc"
want "$OUT" DIAGRAM_after mermaid "after renders with mmdc"
want "$OUT" PNG_after "$RUN/ui/after.png" "after png path reported"

RUN=$(mkrun old-names class sequence flow)
OUT=$(run env)
want "$OUT" DIAGRAM_before none "old diagram names are not rendered"
[ -z "$(key "$OUT" DIAGRAM_class)" ] && ok "no class diagram line" || bad "no class diagram line" "" "$(key "$OUT" DIAGRAM_class)"

RUN=$(mkrun one-missing after)
OUT=$(run env)
want "$OUT" DIAGRAM_before none "missing source is none"
want "$OUT" DIAGRAM_after mermaid "present source renders"

RUN=$(mkrun mmdc-fails after)
OUT=$(run env FAKE_MMDC=fail)
want "$OUT" DIAGRAM_after failed "mmdc failure is reported"
[ -z "$(key "$OUT" PNG_after)" ] && ok "no png path on failure" || bad "no png path on failure" "" "$(key "$OUT" PNG_after)"

RUN=$(mkrun schema before after schema-before schema-after)
OUT=$(PATH="$FAKE_BIN:$PATH" bash "$SCRIPT" "$RUN" schema-before schema-after)
want "$OUT" DIAGRAM_schema-before mermaid "the schema before renders"
want "$OUT" PNG_schema-after "$RUN/ui/schema-after.png" "the schema after png path reported"
[ -z "$(key "$OUT" DIAGRAM_before)" ] && ok "a named run leaves the architecture diagrams alone" || bad "named run" "" "$(key "$OUT" DIAGRAM_before)"

RUN=$(mkrun first-table schema-after)
OUT=$(PATH="$FAKE_BIN:$PATH" bash "$SCRIPT" "$RUN" schema-before schema-after)
want "$OUT" DIAGRAM_schema-before none "a first table has no schema before"

echo
echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
