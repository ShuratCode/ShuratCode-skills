#!/usr/bin/env bash

set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
S="$HERE/../scripts/upgrade-all.sh"
[ -f "$S" ] || { echo "cannot find upgrade-all.sh next to $HERE"; exit 2; }

TMP="$(mktemp -d)" || { echo "mktemp -d failed"; exit 2; }
case "$TMP" in /*/*) ;; *) echo "refusing to run: temp dir looks unsafe: '$TMP'"; exit 2 ;; esac
trap 'rm -rf "$TMP"' EXIT

PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf '  \033[32mok\033[0m    %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf '  \033[31mFAIL\033[0m  %s\n' "$1"; }
has() { # desc pattern text
  if printf '%s\n' "$3" | grep -qE -- "$2"; then ok "$1"; else
    bad "$1 — expected /$2/ in:"; printf '%s\n' "$3" | sed 's/^/      /'; fi
}
lacks() { # desc pattern text
  if printf '%s\n' "$3" | grep -qE -- "$2"; then
    bad "$1 — did not expect /$2/ in:"; printf '%s\n' "$3" | sed 's/^/      /'
  else ok "$1"; fi
}

TOOLS="$TMP/tools"; mkdir -p "$TOOLS"
for t in awk sed grep sort cut tr wc find du rm touch mkdir date dirname basename readlink cat tail head jq ls cp mv chmod env bash; do
  p=$(PATH=/usr/bin:/bin:/usr/local/bin:/opt/homebrew/bin:/usr/sbin type -P "$t") || { echo "missing tool: $t"; exit 2; }
  ln -s "$p" "$TOOLS/$t"
done

new_home() { # dir
  local H="$1"
  ST="$H/state"; STUB="$H/stub"; VDIR="$H/.local/share/claude/versions"
  mkdir -p "$ST" "$STUB" "$VDIR"
  export ST
}

stub() { # name body
  printf '#!/usr/bin/env bash\n%s\n' "$2" > "$STUB/$1"
  chmod +x "$STUB/$1"
}

write_stubs() {
  stub brew '
case "$1" in
  update|cleanup|autoremove) exit 0 ;;
  upgrade) touch "$ST/brew-upgraded"; exit 0 ;;
  outdated)
    case "$*" in
      *--greedy*) cat "$ST/brew-greedy.json" ;;
      *--json*) if [ -f "$ST/brew-upgraded" ]; then cat "$ST/brew-after.json"; else cat "$ST/brew-before.json"; fi ;;
      *--formula*) [ -f "$ST/brew-upgraded" ] || echo git ;;
      *--cask*) [ -f "$ST/brew-upgraded" ] || echo postman ;;
    esac ;;
esac'

  cat > "$VDIR/2.1.355" <<'CL'
#!/usr/bin/env bash
case "$1" in
  --version) echo "$(cat "$ST/claude-version") (Claude Code)" ;;
  update) [ -f "$ST/claude-next" ] && cp "$ST/claude-next" "$ST/claude-version"; echo updated ;;
  plugins)
    case "$*" in
      "plugins marketplace update") exit 0 ;;
      *--available*) echo '{"installed":[],"available":[]}' ;;
      "plugins list --json") cat "$ST/plugins.json" ;;
      "plugins update "*) cat "$ST/update-${3%%@*}.txt" ;;
    esac ;;
esac
CL
  chmod +x "$VDIR/2.1.355"
  ln -s "$VDIR/2.1.355" "$STUB/claude"
  for v in 2.1.292 2.1.310 2.1.312 2.1.400; do echo "bin $v" > "$VDIR/$v"; done

  stub curl 'cat "$ST/claude-changelog.md"'
  stub npm '
case "$*" in
  "outdated -g --json") cat "$ST/npm.json"; exit 1 ;;
  "install -g "*) echo "$3" >> "$ST/npm-installs" ;;
  "prefix -g") echo /fake/prefix ;;
  "cache verify") printf "Content garbage-collected: 3 (100 bytes)\nFinished in 1s\n" ;;
esac'
  stub uv '
echo "$*" >> "$ST/uv-calls"
case "$*" in
  "tool list") if [ -f "$ST/uv-upgraded" ]; then printf "pre-commit v4.7.0\n- pre-commit\n"; else printf "pre-commit v4.6.0\n- pre-commit\n"; fi ;;
  "tool upgrade --all") touch "$ST/uv-upgraded" ;;
  "cache prune") [ -f "$ST/uv-locked" ] && { echo "error: Timeout (30s) when waiting for lock on cache"; exit 2; }; echo "Removed 10 files (1.0GiB)" ;;
  "cache clean") echo "Removed 99 files (140.0GiB)" ;;
esac'
  stub mas '
case "$1" in
  outdated) [ -f "$ST/mas-upgraded" ] || printf " 682658836  GarageBand          (10.4.14        -> 10.4.15)\n6745342698  uBlock Origin Lite  (2026.1110.1816 -> 2026.1218.1630)\n" ;;
  upgrade) touch "$ST/mas-upgraded" ;;
esac'
  stub sudo '
[ -f "$ST/sudo-ok" ] || exit 1
shift
[ "$1" = true ] && exit 0
"$@"'
  stub softwareupdate 'printf "Software Update found the following new or updated software:\n* Label: macOS 27.3.1-26C91\n\tTitle: macOS 27.3.1\n"'
  stub pip3 'echo "Files removed: 12"'
  stub bun 'echo "Cache removed"'
  stub pnpm 'echo "Removed 4 packages"'
  stub pre-commit 'echo "2 repo(s) removed."'
  stub poetry '
case "$*" in
  "cache list") printf "PyPI\n_default_cache\n" ;;
  *) echo "cleared $*" >> "$ST/poetry-calls"; echo done ;;
esac'
}

write_fixtures() {
  echo 2.1.355 > "$ST/claude-version"
  echo 2.1.356 > "$ST/claude-next"
  printf '# Changelog\n\n## 2.1.356\n\n- new in 356\n\n## 2.1.355\n\n- old in 355\n' > "$ST/claude-changelog.md"

  cat > "$ST/brew-before.json" <<'J'
{"formulae":[{"name":"git","installed_versions":["2.56.1"],"current_version":"2.98.0","pinned":false},
             {"name":"pinnedpkg","installed_versions":["1.0"],"current_version":"2.0","pinned":true}],
 "casks":[{"name":"postman","installed_versions":["12.41.7"],"current_version":"12.42.1"}]}
J
  echo '{"formulae":[{"name":"pinnedpkg","installed_versions":["1.0"],"current_version":"2.0","pinned":true}],"casks":[{"name":"postman","installed_versions":["12.41.7"],"current_version":"12.42.1"}]}' > "$ST/brew-after.json"
  echo '{"formulae":[],"casks":[{"name":"postman","installed_versions":["12.41.7"],"current_version":"12.42.1"},{"name":"logi-options+","installed_versions":["2.9"],"current_version":"3.0"}]}' > "$ST/brew-greedy.json"

  cat > "$ST/plugins.json" <<'J'
{"installed":[{"id":"demo@mkt","version":"1.0.0","scope":"user","installPath":"/x"},
              {"id":"shu@ShuratCode-skills","version":"0.2.0","scope":"user","installPath":"/y"}]}
J
  echo '✔ Plugin "demo" updated from 1.0.0 to 1.1.0 for scope user.' > "$ST/update-demo.txt"
  echo '✔ Plugin "shu" updated from 0.2.0 to 0.3.0 for scope user.' > "$ST/update-shu.txt"
  local P="$H/.claude/plugins"
  mkdir -p "$P/cache/mkt/demo/1.1.0" "$P/marketplaces/ShuratCode-skills"
  printf '# Changelog\n\n## [1.1.0] - 2026-12-21\n\n- demo new in 1.1.0\n\n## [1.0.0] - 2026-12-01\n\n- demo old in 1.0.0\n' > "$P/cache/mkt/demo/1.1.0/CHANGELOG.md"
  cat > "$P/marketplaces/ShuratCode-skills/CHANGELOG.md" <<'C'
# Changelog

## 0.36.0 — 2026-12-22

### `shu` 0.2.0 → 0.3.0: newest

- shu-030 note

### `other` 1.0.0 → 1.1.0: unrelated

- other-plugin note

## 0.35.0 — 2026-12-20

### `shu` 0.1.0 → 0.2.0: older

- shu-020 note
C

  cat > "$ST/npm.json" <<'J'
{"npm":{"current":"12.0.2","latest":"12.2.3"},
 "aws-cdk":{"current":"2.1149.0","latest":"2.1151.0"},
 "@mermaid-js/mermaid-cli":{"current":"11.17.0","latest":"12.2.0"},
 "zero-pkg":{"current":"0.1.0","latest":"0.2.0"},
 "patch-zero":{"current":"0.0.182","latest":"0.0.190"}}
J
}

run() { # home
  env -i HOME="$1" PATH="$STUB:$TOOLS" ST="$ST" TMPDIR="$1" \
    UPGRADE_ALL_CLAUDE_VERSIONS_DIR="$VDIR" bash "$S" 2>&1
}

echo "upgrade-all: full run with every source outdated"
H="$TMP/home1"; new_home "$H"; write_stubs; write_fixtures
OUT=$(run "$H")
CHG=$(sed -n 's/^CHANGES: //p' <<<"$OUT")
CHANGES_TEXT=$([ -n "$CHG" ] && cat "$CHG")

has   "brew lists each upgraded formula"         '^brew/git: UPGRADED — 2\.56\.1 → 2\.98\.0' "$OUT"
has   "brew flags a package that stayed old"     '^brew/postman: FAILED — still outdated' "$OUT"
lacks "brew skips pinned formulae"               'pinnedpkg' "$OUT"
has   "brew reports self-updating casks"         '^brew/logi-options\+: AVAILABLE — .*--greedy logi-options\+' "$OUT"
lacks "a failed cask is not also AVAILABLE"      '^brew/postman: AVAILABLE' "$OUT"

has   "claude update reports the version move"   '^claude-code: UPGRADED — 2\.1\.355 → 2\.1\.356' "$OUT"
has   "claude changelog has the new release"     'new in 356' "$CHANGES_TEXT"
lacks "claude changelog stops at the old one"    'old in 355' "$CHANGES_TEXT"

has   "old claude versions are removed"          '^claude-versions: CLEANED — removed 2 old version\(s\) .*kept 2\.1\.355 and 2\.1\.312' "$OUT"
[ ! -e "$VDIR/2.1.292" ] && [ ! -e "$VDIR/2.1.310" ] && ok "2.1.292 and 2.1.310 deleted" || bad "old versions still on disk"
[ -e "$VDIR/2.1.355" ] && [ -e "$VDIR/2.1.312" ] && ok "current and previous kept" || bad "current or previous version deleted"
[ -e "$VDIR/2.1.400" ] && ok "a version newer than current is kept" || bad "newer version deleted"

has   "plugin upgrade is reported"               '^demo: UPGRADED — 1\.0\.0 → 1\.1\.0' "$OUT"
has   "plugin CHANGELOG.md excerpt is recorded"  'demo new in 1\.1\.0' "$CHANGES_TEXT"
lacks "plugin excerpt stops at the old version"  'demo old in 1\.0\.0' "$CHANGES_TEXT"
has   "marketplace changelog section is used"    'shu-030 note' "$CHANGES_TEXT"
lacks "other plugins' sections are left out"     'other-plugin note' "$CHANGES_TEXT"
lacks "older sections of the plugin are left out" 'shu-020 note' "$CHANGES_TEXT"

has   "npm minor bump is installed"              '^npm/aws-cdk: UPGRADED — 2\.1149\.0 → 2\.1151\.0' "$OUT"
has   "npm major bump is only reported"          '^npm/@mermaid-js/mermaid-cli: AVAILABLE — 11\.17\.0 → 12\.2\.0 is a major bump' "$OUT"
has   "npm 0.x minor bump counts as major"       '^npm/zero-pkg: AVAILABLE' "$OUT"
has   "npm 0.0.x patch bump is installed"        '^npm/patch-zero: UPGRADED' "$OUT"
INST=$(cat "$ST/npm-installs" 2>/dev/null)
lacks "major bumps are never installed"          'mermaid|zero-pkg@' "$INST"
[ "$(tail -1 <<<"$INST")" = "npm@12.2.3" ] && ok "npm upgrades itself last" || bad "npm not last: $INST"

has   "uv tool upgrade is reported"              '^uv/pre-commit: UPGRADED — v4\.6\.0 → v4\.7\.0' "$OUT"
has   "app store needs root without sudo"        '^app-store/uBlock Origin Lite: AVAILABLE — .*needs root' "$OUT"
[ ! -f "$ST/mas-upgraded" ] && ok "mas upgrade not run without sudo" || bad "mas upgrade ran without sudo"
has   "macOS updates are reported"               "^macos: AVAILABLE — macOS 27\.3\.1-26C91 — softwareupdate -i 'macOS 27\.3\.1-26C91'" "$OUT"

has   "first run prunes the uv cache"            '^cache/uv: CLEANED — Removed 10 files' "$OUT"
lacks "first run never runs a full uv clean"     'cache clean' "$(cat "$ST/uv-calls")"
has   "npm cache verify runs"                    '^cache/npm: CLEANED — Content garbage-collected' "$OUT"
has   "pip cache purge runs"                     '^cache/pip: CLEANED — Files removed: 12' "$OUT"
has   "each poetry cache is cleared"             '^cache/poetry-_default_cache: CLEANED' "$OUT"
has   "pre-commit gc runs"                       '^cache/pre-commit: CLEANED' "$OUT"
has   "summary names the changes file"           '^CHANGES: ' "$OUT"

echo
echo "upgrade-all: second run with sudo and an old uv stamp"
rm -f "$ST/brew-upgraded" "$ST/uv-calls"
touch "$ST/sudo-ok"
touch -t 202001010000 "$H/.cache/upgrade-all/uv-cache-clean.stamp"
OUT2=$(run "$H")
has   "mas upgrades with sudo"                   '^app-store/GarageBand: UPGRADED — 10\.4\.14 → 10\.4\.15' "$OUT2"
has   "old stamp triggers a full uv clean"       '^cache/uv: CLEANED — Removed 99 files' "$OUT2"
[ -n "$(find "$H/.cache/upgrade-all/uv-cache-clean.stamp" -mtime -1)" ] && ok "stamp refreshed after full clean" || bad "stamp not refreshed"
has   "claude reports CURRENT when unchanged"    '^claude-code: CURRENT — 2\.1\.356' "$OUT2"
lacks "nothing left to prune keeps quiet"        '^claude-versions:' "$OUT2"

echo
echo "upgrade-all: uv cache locked by a running process"
rm -f "$ST/brew-upgraded"; touch "$ST/uv-locked"
OUT4=$(run "$H")
has   "a locked uv cache is SKIPPED, not FAILED" '^cache/uv: SKIPPED — cache in use' "$OUT4"

echo
echo "upgrade-all: tools missing"
H="$TMP/home2"; new_home "$H"
OUT3=$(run "$H")
has   "no brew → SKIPPED"                        '^homebrew: SKIPPED' "$OUT3"
has   "no npm → SKIPPED"                         '^npm-global: SKIPPED' "$OUT3"
has   "no uv → SKIPPED"                          '^uv-tools: SKIPPED' "$OUT3"
has   "no mas → SKIPPED"                         '^app-store: SKIPPED' "$OUT3"
lacks "no cache lines without tools"             '^cache/' "$OUT3"
has   "summary block closes"                     '^=== END SUMMARY ===' "$OUT3"

echo
echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
