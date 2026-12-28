#!/usr/bin/env bash
set -u

RUN_DIR="${1:?usage: fr-diagrams.sh <RUN_DIR> [diagram ...]}"
shift
[ $# -gt 0 ] || set -- before after
UI="$RUN_DIR/ui"
# shellcheck disable=SC1090
[ -f "$RUN_DIR/state.env" ] && . "$RUN_DIR/state.env"

render_mermaid() {
  local d="$1"
  command -v mmdc >/dev/null 2>&1 || return 1
  mmdc -i "$UI/$d.mmd" -o "$UI/$d.png" -b white -s 2 > "$UI/$d.mmdc.log" 2>&1 && [ -s "$UI/$d.png" ]
}

echo "=== FRESH-REVIEW DIAGRAMS ==="
echo "RENDERER: mermaid"
for d in "$@"; do
  if [ ! -f "$UI/$d.mmd" ]; then
    echo "DIAGRAM_$d: none"
    continue
  fi
  rm -f "$UI/$d.png" "$UI/$d.svg" "$UI/$d.excalidraw"
  if render_mermaid "$d"; then
    echo "DIAGRAM_$d: mermaid"
    echo "PNG_$d: $UI/$d.png"
  else
    echo "DIAGRAM_$d: failed"
  fi
done
echo "=== END ==="
