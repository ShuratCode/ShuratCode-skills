#!/usr/bin/env bash
# upgrade-all.sh — runs every routine local upgrade and prints ONE compact summary.
#
# Design goal: do all the noisy work here so the calling skill only has to read a
# short structured summary (token savings). Verbose per-step output is written to a
# log file; only a concise SUMMARY block is printed to stdout.
#
# Output contract (stdout):
#   A single block delimited by "=== UPGRADE-ALL SUMMARY ===" / "=== END SUMMARY ==="
#   with one "key: STATUS — detail" line per component, plus a LOG: path line.
#   STATUS is one of: UPGRADED | CURRENT | SKIPPED | FAILED | AVAILABLE | CLEANED
#   (AVAILABLE marks something the run found but did not install.)
#   A CHANGES: path line names the changelog excerpts for what upgraded.

set -u

LOG="${TMPDIR:-/tmp}/upgrade-all-$(date +%Y%m%d-%H%M%S).log"
: > "$LOG"
CHANGES="${LOG%.log}-changes.md"
: > "$CHANGES"
STATE_DIR="${UPGRADE_ALL_STATE_DIR:-$HOME/.cache/upgrade-all}"
CLAUDE_VERSIONS_DIR="${UPGRADE_ALL_CLAUDE_VERSIONS_DIR:-$HOME/.local/share/claude/versions}"
CLAUDE_CHANGELOG_URL="${UPGRADE_ALL_CLAUDE_CHANGELOG_URL:-https://raw.githubusercontent.com/anthropics/claude-code/main/CHANGELOG.md}"
UV_CLEAN_DAYS="${UPGRADE_ALL_UV_CLEAN_DAYS:-30}"
COOLDOWN_DAYS="${UPGRADE_ALL_COOLDOWN_DAYS:-7}"
COOLDOWN_DATE=$(date -v-"${COOLDOWN_DAYS}"d +%Y-%m-%d 2>/dev/null || date -d "$COOLDOWN_DAYS days ago" +%Y-%m-%d)

HAVE_JQ=0
command -v jq >/dev/null 2>&1 && HAVE_JQ=1

# Accumulators for the summary (parallel arrays kept simple for portability).
SUMMARY=""

add() { # name  status  detail
  SUMMARY+="$1: $2 — $3"$'\n'
}

logrun() { # description  command...
  local desc="$1"; shift
  {
    echo "### $desc"
    echo "\$ $*"
  } >> "$LOG"
  "$@" >> "$LOG" 2>&1
  local rc=$?
  echo "(exit $rc)" >> "$LOG"
  return $rc
}

tail_log() { tail -n 8 "$LOG" | sed 's/^/    /'; }

version_re() {
  printf '(^|[^0-9.])%s([^0-9.]|$)' "$(printf '%s' "$1" | sed 's/\./[.]/g')"
}

excerpt_releases() {
  awk -v stop="$(version_re "$1")" '
    /^## / {
      if ($0 ~ stop) exit
      on = ($0 ~ /[0-9]+[.][0-9]+/ && tolower($0) !~ /unreleased/)
    }
    on && n < 150 { print; n++ }'
}

excerpt_marketplace() {
  awk -v head="^### \`$1\`" -v stop="$(version_re "$2")" '
    /^## / { released = (tolower($0) !~ /unreleased/) }
    /^##/ {
      on = 0
      if (released && $0 ~ head) {
        to = $0; sub(/:.*/, "", to); sub(/.*→/, "", to)
        if (to ~ stop) exit
        on = 1
      }
    }
    on && n < 150 { print; n++ }'
}

version_gt() {
  [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -1)" = "$1" ]
}

record_changes() {
  [ -n "$2" ] || return 0
  printf '=== %s ===\n%s\n\n' "$1" "$2" >> "$CHANGES"
}

major_of() {
  case "$1" in
    0.*) printf '%s\n' "$1" | cut -d. -f1-2 ;;
    *) printf '%s\n' "$1" | cut -d. -f1 ;;
  esac
}

clean_step() {
  local name="$1" pat="$2" out rc detail; shift 2
  echo "### cache $name: $*" >> "$LOG"
  out=$("$@" 2>&1); rc=$?
  printf '%s\n(exit %s)\n' "$out" "$rc" >> "$LOG"
  detail=$(printf '%s\n' "$out" | grep -v '^[[:space:]]*$' | grep -E -- "${pat:-.}" | tail -1 | cut -c1-120)
  if [ "$rc" -eq 0 ]; then
    add "cache/$name" "CLEANED" "${detail:-done}"
  elif printf '%s' "$out" | grep -q 'waiting for lock'; then
    add "cache/$name" "SKIPPED" "cache in use by a running process (often an MCP server started with uvx)"
  else
    add "cache/$name" "FAILED" "$* exited $rc"
  fi
  return "$rc"
}

# ---------------------------------------------------------------------------
# 1) Homebrew
# ---------------------------------------------------------------------------
if command -v brew >/dev/null 2>&1; then
  if logrun "brew update" brew update; then
    n_formula=$(brew outdated --formula 2>/dev/null | wc -l | tr -d ' ')
    n_cask=$(brew outdated --cask 2>/dev/null | wc -l | tr -d ' ')
    brew_rows() {
      [ "$HAVE_JQ" -eq 1 ] || return 0
      local json
      json=$(brew outdated "$@" --json=v2 2>>"$LOG")
      printf '%s' "$json" | jq -e 'has("formulae") and has("casks")' >/dev/null 2>&1 || return 1
      printf '%s' "$json" | jq -r '
        (.formulae + .casks)[] | select(.pinned != true)
        | [.name, (.installed_versions[-1] // "?"), .current_version] | @tsv'
    }
    BREW_BEFORE=$(brew_rows) || add "brew-packages" "FAILED" "brew outdated failed before the upgrade; no per-package lines"
    fail=0
    logrun "brew upgrade" brew upgrade || fail=1
    logrun "brew upgrade --cask" brew upgrade --cask || fail=1
    brew_after_ok=1
    BREW_AFTER=$(brew_rows) || brew_after_ok=0
    BREW_GREEDY=$(brew_rows --cask --greedy-auto-updates) || BREW_GREEDY=""
    logrun "brew cleanup --prune=all" brew cleanup --prune=all || true
    logrun "brew autoremove" brew autoremove || true
    if [ "$fail" -ne 0 ]; then
      add "homebrew" "FAILED" "see log; outdated before: ${n_formula} formulae / ${n_cask} casks"
    elif [ "${n_formula}" = "0" ] && [ "${n_cask}" = "0" ]; then
      add "homebrew" "CURRENT" "no outdated formulae or casks"
    else
      add "homebrew" "UPGRADED" "${n_formula} formulae, ${n_cask} casks"
    fi
    if [ "$brew_after_ok" -eq 0 ] && [ -n "$BREW_BEFORE" ]; then
      add "brew-packages" "FAILED" "brew outdated failed after the upgrade; cannot confirm which packages moved"
      BREW_BEFORE=""
    fi
    while IFS=$'\t' read -r name old new; do
      [ -z "$name" ] && continue
      if printf '%s\n' "$BREW_AFTER" | cut -f1 | grep -qxF "$name"; then
        add "brew/$name" "FAILED" "still outdated: $old → $new"
      else
        add "brew/$name" "UPGRADED" "$old → $new"
      fi
    done < <(printf '%s\n' "$BREW_BEFORE")
    while IFS=$'\t' read -r name old new; do
      [ -z "$name" ] && continue
      printf '%s\n' "$BREW_AFTER" | cut -f1 | grep -qxF "$name" && continue
      add "brew/$name" "AVAILABLE" "$old → $new, updates itself — brew upgrade --cask --greedy-auto-updates $name"
    done < <(printf '%s\n' "$BREW_GREEDY")
  else
    add "homebrew" "FAILED" "brew update failed"
  fi
else
  add "homebrew" "SKIPPED" "brew not installed"
fi

# ---------------------------------------------------------------------------
# Claude Code CLI
# ---------------------------------------------------------------------------
claude_version() { claude --version 2>/dev/null | awk 'NR == 1 { print $1 }'; }

claude_versions() {
  local f b
  for f in "$CLAUDE_VERSIONS_DIR"/*; do
    b="${f##*/}"
    [[ "$b" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] && printf '%s\n' "$b"
  done
}

if command -v claude >/dev/null 2>&1; then
  cc_old=$(claude_version)
  if logrun "claude update" claude update; then
    cc_new=$(claude_version)
    if [ -n "$cc_old" ] && [ "$cc_old" != "$cc_new" ]; then
      add "claude-code" "UPGRADED" "$cc_old → ${cc_new:-unknown}"
      if command -v curl >/dev/null 2>&1; then
        record_changes "claude-code $cc_old → $cc_new" \
          "$(curl -fsSL --max-time 20 "$CLAUDE_CHANGELOG_URL" 2>>"$LOG" | excerpt_releases "$cc_old")"
      fi
    else
      add "claude-code" "CURRENT" "${cc_new:-unknown}"
    fi
  else
    add "claude-code" "FAILED" "claude update failed"
  fi

  cc_bin=$(command -v claude)
  cc_target=$(readlink "$cc_bin" 2>/dev/null)
  cc_cur=$(basename "$cc_target")
  if [ -d "$CLAUDE_VERSIONS_DIR" ] && [ "$(dirname "$cc_target")" = "$CLAUDE_VERSIONS_DIR" ] \
     && [[ "$cc_cur" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] && version_gt 1.10.0 1.9.0; then
    cc_prev=$(claude_versions | { cat; echo "$cc_cur"; } | sort -uV | awk -v c="$cc_cur" '$0 == c { print p; exit } { p = $0 }')
    removed=0; freed_kb=0; in_use=""
    while IFS= read -r v; do
      [ -z "$v" ] && continue
      [ "$v" = "$cc_cur" ] || [ "$v" = "$cc_prev" ] || [ "$v" = "$cc_old" ] && continue
      version_gt "$v" "$cc_cur" && continue
      f="$CLAUDE_VERSIONS_DIR/$v"
      [ -f "$f" ] && [ ! -L "$f" ] || continue
      if command -v lsof >/dev/null 2>&1 && [ -n "$(lsof -t -- "$f" 2>/dev/null)" ]; then
        in_use="$in_use $v"
        continue
      fi
      kb=$(du -sk "$f" | cut -f1)
      if rm -f "$f"; then
        removed=$((removed + 1)); freed_kb=$((freed_kb + kb))
        echo "removed claude version $v" >> "$LOG"
      fi
    done < <(claude_versions)
    if [ "$removed" -gt 0 ]; then
      add "claude-versions" "CLEANED" "removed $removed old version(s) ($((freed_kb / 1024)) MB), kept $cc_cur${cc_prev:+ and $cc_prev}${in_use:+, in use:$in_use}"
    elif [ -n "$in_use" ]; then
      add "claude-versions" "SKIPPED" "old version(s) still running:$in_use"
    fi
  fi
fi

# ---------------------------------------------------------------------------
# 2) Claude plugins
#
# Update loop: enumerate whatever `claude plugins list --json` reports and update
# each one, so the set is never a stale hardcoded list — a newly installed plugin is
# picked up automatically. `upgrade-all` updates itself last: a new version
# installs into a sibling directory (cache/<mkt>/<plugin>/<version>/) rather
# than overwriting the running script, but keeping it last avoids any question
# about bash re-reading a file mid-execution.
#
# Then report plugins that are available but not installed in this plugin's own
# marketplace, so a newly published one surfaces instead of staying invisible.
# ---------------------------------------------------------------------------
if command -v claude >/dev/null 2>&1; then
  MKT_FAILED=0
  STALE_MKTS=""
  logrun "claude plugins marketplace update" claude plugins marketplace update || MKT_FAILED=1

  list_plugins() {
    local rows=""
    if [ "$HAVE_JQ" -eq 1 ]; then
      rows=$(claude plugins list --json 2>/dev/null | jq -r '
        (if type == "array" then . else .installed end)[]
        | select((.installPath // "") != "")
        | [.id, (.version // "unknown"), (.scope // "")] | @tsv' 2>/dev/null)
    fi
    if [ -z "$rows" ]; then
      rows=$(claude plugins list 2>/dev/null | awk '
        function flush() { if (id != "") print id "\t" ver "\t" sc; id = "" }
        $1 == "❯" && NF == 2 && $2 ~ /^[^@]+@[^@]+$/ {
          flush(); id = $2; ver = "unknown"; sc = (id ~ /@synced$/) ? "synced" : "local"; next
        }
        $1 == "Version:" && id != "" { ver = $2 }
        END { flush() }')
    fi
    printf '%s\n' "$rows" | awk -F'\t' 'NF >= 2 && !seen[$1]++'
  }

  version_of() { # id  rows
    printf '%s\n' "$2" | awk -F'\t' -v id="$1" '$1 == id { print $2; exit }'
  }

  PLUGINS=$(list_plugins)
  INSTALLED_IDS=$(printf '%s\n' "$PLUGINS" | awk -F'\t' '$3 != "synced" { print $1 }')
  SYNCED_IDS=$(printf '%s\n' "$PLUGINS" | awk -F'\t' '$3 == "synced" { print $1 }')
  SELF_ID=$(printf '%s\n' "$INSTALLED_IDS" | grep -E '^upgrade-all@' | head -1)

  plugin_changes() {
    local id="$1" name="${1%%@*}" mkt="${1#*@}" dir excerpt=""
    dir="$HOME/.claude/plugins/cache/$mkt/$name/$3"
    if [ -f "$dir/CHANGELOG.md" ]; then
      excerpt=$(excerpt_releases "$2" < "$dir/CHANGELOG.md")
    elif [ -f "$HOME/.claude/plugins/marketplaces/$mkt/CHANGELOG.md" ]; then
      excerpt=$(excerpt_marketplace "$name" "$2" < "$HOME/.claude/plugins/marketplaces/$mkt/CHANGELOG.md")
    fi
    record_changes "$name $2 → $3" "${excerpt:-no changelog found in $dir or the $mkt marketplace}"
  }

  update_plugin() { # id
    local id="$1" name="${1%%@*}" out rc old new moved stale
    echo "### claude plugins update $id" >> "$LOG"
    out=$(claude plugins update "$id" 2>&1); rc=$?
    printf '%s\n' "$out" >> "$LOG"

    stale=$(printf '%s' "$out" | sed -n "s/.*Failed to refresh marketplace '\([^']*\)'.*/\1/p" | head -1)
    if [ -n "$stale" ]; then
      case " $STALE_MKTS " in
        *" $stale "*) ;;
        *) STALE_MKTS="${STALE_MKTS:+$STALE_MKTS }$stale" ;;
      esac
    fi

    if [ "$rc" -ne 0 ]; then
      add "$name" "FAILED" "update $id failed"
      return
    fi

    moved=$(printf '%s' "$out" | sed -n 's/.* updated from \([^ ]*\) to \([^ ]*\).*/\1 \2/p' | head -1 | sed 's/\.$//')
    old="${moved%% *}"
    new="${moved#* }"
    if [ -z "$moved" ]; then
      old=$(version_of "$id" "$PLUGINS")
      new=$(printf '%s' "$out" | sed -n 's/.*latest version (\([^)]*\)).*/\1/p' | head -1)
    fi

    if printf '%s' "$out" | grep -qiE "already|up to date|up-to-date|no update"; then
      add "$name" "CURRENT" "${new:-${old:-unknown}} ($id)"
    else
      [ -z "$new" ] && new=$(version_of "$id" "$(list_plugins)")
      add "$name" "UPGRADED" "${old:-unknown} → ${new:-unknown} ($id)"
      plugin_changes "$id" "${old:-unknown}" "${new:-unknown}"
    fi
  }

  if [ -z "$INSTALLED_IDS" ]; then
    add "claude-plugins" "SKIPPED" "no installed plugins found"
  else
    # Every plugin except self in listed order, then self last. Process
    # substitution (not a pipe) keeps `add` in the current shell so SUMMARY
    # survives the loop.
    while IFS= read -r id; do
      [ -z "$id" ] && continue
      [ "$id" = "$SELF_ID" ] && continue
      update_plugin "$id"
    done < <(printf '%s\n' "$INSTALLED_IDS")
    [ -n "$SELF_ID" ] && update_plugin "$SELF_ID"
  fi

  while IFS= read -r id; do
    [ -z "$id" ] && continue
    add "${id%%@*}" "SKIPPED" "synced from claude.ai, manage it there ($id)"
  done < <(printf '%s\n' "$SYNCED_IDS")

  if [ "$MKT_FAILED" -eq 1 ] || [ -n "$STALE_MKTS" ]; then
    add "marketplace" "FAILED" "refresh failed${STALE_MKTS:+ for $STALE_MKTS}, versions may be stale"
  fi

  # ---- available-but-not-installed, scoped to this plugin's marketplace -----
  HOME_MKT="${SELF_ID#*@}"
  [ "$HOME_MKT" = "$SELF_ID" ] && HOME_MKT=""   # no '@' in SELF_ID means no match
  if [ -z "$HOME_MKT" ] && [ -n "${CLAUDE_PLUGIN_ROOT:-}" ]; then
    # .../plugins/cache/<marketplace>/<plugin>/<version>
    HOME_MKT=$(printf '%s' "$CLAUDE_PLUGIN_ROOT" | awk -F'/cache/' 'NF>1{split($2,a,"/"); print a[1]}')
  fi

  if [ -z "$HOME_MKT" ]; then
    add "new-plugins" "SKIPPED" "could not determine home marketplace"
  elif [ "$HAVE_JQ" -eq 0 ]; then
    add "new-plugins" "SKIPPED" "jq not installed (needed to diff available plugins)"
  else
    AVAIL_JSON=$(claude plugins list --available --json 2>/dev/null)
    if [ -z "$AVAIL_JSON" ]; then
      add "new-plugins" "SKIPPED" "could not query available plugins"
    else
      NEW_PLUGINS=$(printf '%s' "$AVAIL_JSON" | jq -r --arg mkt "$HOME_MKT" '
        (.installed | map(.id)) as $inst
        | .available[]
        | select(.marketplaceName == $mkt)
        | select(.pluginId as $p | ($inst | index($p)) | not)
        | .pluginId' 2>/dev/null)
      if [ -z "$NEW_PLUGINS" ]; then
        add "new-plugins" "CURRENT" "none available in $HOME_MKT"
      else
        while IFS= read -r pid; do
          [ -z "$pid" ] && continue
          add "${pid%%@*}" "AVAILABLE" "in $HOME_MKT, not installed — claude plugins install $pid"
        done < <(printf '%s\n' "$NEW_PLUGINS")
      fi
    fi
  fi
else
  add "claude-plugins" "SKIPPED" "claude CLI not found"
fi

# ---------------------------------------------------------------------------
# npm global packages
# ---------------------------------------------------------------------------
if ! command -v npm >/dev/null 2>&1; then
  add "npm-global" "SKIPPED" "npm not installed"
elif [ "$HAVE_JQ" -eq 0 ]; then
  add "npm-global" "SKIPPED" "jq not installed (needed to read npm outdated)"
else
  npm_global_version() {
    npm ls -g --depth 0 --json 2>>"$LOG" | jq -r --arg n "$1" '.dependencies[$n].version // empty'
  }
  NPM_JSON=$(npm outdated -g --json 2>>"$LOG")
  printf '### npm outdated -g --json\n%s\n' "$NPM_JSON" >> "$LOG"
  [ -n "$NPM_JSON" ] || NPM_JSON='{}'
  if ! printf '%s' "$NPM_JSON" | jq -e 'type == "object" and (has("error") | not)' >/dev/null 2>&1; then
    add "npm-global" "FAILED" "npm outdated -g failed (offline or registry error)"
  else
    NPM_ROWS=$(printf '%s' "$NPM_JSON" | jq -r '
      to_entries[] | select(.value.current != null and .value.latest != null)
      | [.key, .value.current, .value.latest, (.value.location // "")] | @tsv' \
      | awk -F'\t' '$1 == "npm" { last = $0; next } { print } END { if (last != "") print last }')
    if [ -z "$NPM_ROWS" ]; then
      add "npm-global" "CURRENT" "no outdated global packages ($(npm prefix -g 2>/dev/null))"
    else
      while IFS=$'\t' read -r name cur latest loc; do
        [ -z "$name" ] && continue
        if [ -n "$loc" ] && [ -L "$loc" ]; then
          add "npm/$name" "SKIPPED" "linked install (npm link), not touched"
        elif ! version_gt "$latest" "$cur"; then
          add "npm/$name" "SKIPPED" "registry latest $latest is not newer than $cur"
        elif [ "$(major_of "$cur")" != "$(major_of "$latest")" ]; then
          add "npm/$name" "AVAILABLE" "$cur → $latest is a major bump — npm install -g $name@$latest"
        elif logrun "npm install -g $name@^$cur --before=$COOLDOWN_DATE" \
               npm install -g "$name@^$cur" --before="$COOLDOWN_DATE"; then
          new=$(npm_global_version "$name")
          if [ -n "$new" ] && [ "$new" != "$cur" ]; then
            add "npm/$name" "UPGRADED" "$cur → $new"
          else
            add "npm/$name" "SKIPPED" "$latest is newer than the ${COOLDOWN_DAYS}-day cooldown"
          fi
        else
          add "npm/$name" "FAILED" "npm install -g $name@^$cur failed"
        fi
      done < <(printf '%s\n' "$NPM_ROWS")
    fi
  fi
fi

# ---------------------------------------------------------------------------
# uv tools
# ---------------------------------------------------------------------------
uv_tools() {
  local out
  out=$(uv tool list 2>>"$LOG") || return 1
  printf '%s\n' "$out" | awk '$1 != "-" && $2 ~ /^v[0-9]/ { print $1 "\t" $2 }'
}

if command -v uv >/dev/null 2>&1; then
  if ! UV_BEFORE=$(uv_tools); then
    add "uv-tools" "FAILED" "uv tool list failed"
  elif [ -z "$UV_BEFORE" ]; then
    add "uv-tools" "SKIPPED" "no uv tools installed"
  elif logrun "uv tool upgrade --all --exclude-newer $COOLDOWN_DATE" \
         uv tool upgrade --all --exclude-newer "$COOLDOWN_DATE"; then
    UV_AFTER=$(uv_tools) || UV_AFTER=""
    moved=0
    while IFS=$'\t' read -r name old; do
      [ -z "$name" ] && continue
      new=$(printf '%s\n' "$UV_AFTER" | awk -F'\t' -v n="$name" '$1 == n { print $2 }')
      if [ -n "$new" ] && [ "$new" != "$old" ]; then
        add "uv/$name" "UPGRADED" "$old → $new"
        moved=$((moved + 1))
      fi
    done < <(printf '%s\n' "$UV_BEFORE")
    [ "$moved" -eq 0 ] && add "uv-tools" "CURRENT" "$(printf '%s\n' "$UV_BEFORE" | wc -l | tr -d ' ') tools up to date"
  else
    add "uv-tools" "FAILED" "uv tool upgrade --all failed"
  fi
else
  add "uv-tools" "SKIPPED" "uv not installed"
fi

# ---------------------------------------------------------------------------
# Mac App Store
# ---------------------------------------------------------------------------
mas_rows() {
  local out
  out=$(mas outdated 2>>"$LOG") || return 1
  printf '%s\n' "$out" \
    | sed -nE 's/^ *([0-9]+) +(.*[^ ]) +\(([^ ]+) +-> +([^ )]+)\).*/\1	\2	\3	\4/p'
}

if command -v mas >/dev/null 2>&1; then
  if ! MAS_BEFORE=$(mas_rows); then
    add "app-store" "FAILED" "mas outdated failed"
  elif [ -z "$MAS_BEFORE" ]; then
    add "app-store" "CURRENT" "no outdated apps"
  elif sudo -n true 2>/dev/null; then
    logrun "sudo mas upgrade" sudo -n mas upgrade || add "app-store" "FAILED" "sudo mas upgrade failed"
    if ! MAS_AFTER=$(mas_rows); then
      add "app-store" "FAILED" "mas outdated failed after the upgrade; cannot confirm which apps moved"
      MAS_BEFORE=""
    fi
    while IFS=$'\t' read -r id name old new; do
      [ -z "$id" ] && continue
      if printf '%s\n' "$MAS_AFTER" | cut -f1 | grep -qxF "$id"; then
        add "app-store/$name" "FAILED" "still outdated: $old → $new"
      else
        add "app-store/$name" "UPGRADED" "$old → $new"
      fi
    done < <(printf '%s\n' "$MAS_BEFORE")
  else
    while IFS=$'\t' read -r id name old new; do
      [ -z "$id" ] && continue
      add "app-store/$name" "AVAILABLE" "$old → $new, needs root — sudo mas upgrade"
    done < <(printf '%s\n' "$MAS_BEFORE")
  fi
else
  add "app-store" "SKIPPED" "mas not installed"
fi

# ---------------------------------------------------------------------------
# macOS updates (reported, never installed)
# ---------------------------------------------------------------------------
if command -v softwareupdate >/dev/null 2>&1; then
  SU_OUT=$(softwareupdate -l 2>&1); su_rc=$?
  printf '### softwareupdate -l\n%s\n(exit %s)\n' "$SU_OUT" "$su_rc" >> "$LOG"
  SU_LABELS=$(printf '%s\n' "$SU_OUT" | sed -n 's/^\* Label: //p')
  if [ "$su_rc" -ne 0 ]; then
    add "macos" "FAILED" "softwareupdate -l exited $su_rc"
  elif [ -z "$SU_LABELS" ]; then
    add "macos" "CURRENT" "no macOS updates"
  else
    while IFS= read -r label; do
      [ -z "$label" ] && continue
      add "macos" "AVAILABLE" "$label — softwareupdate -i '$label'"
    done < <(printf '%s\n' "$SU_LABELS")
  fi
fi

# ---------------------------------------------------------------------------
# Cache cleanup
# ---------------------------------------------------------------------------
if command -v uv >/dev/null 2>&1; then
  mkdir -p "$STATE_DIR"
  UV_STAMP="$STATE_DIR/uv-cache-clean.stamp"
  if [ ! -f "$UV_STAMP" ]; then
    touch "$UV_STAMP"
    UV_LOCK_TIMEOUT=30 clean_step uv Removed uv cache prune
  elif [ -n "$(find "$UV_STAMP" -mtime "+$UV_CLEAN_DAYS" 2>/dev/null)" ]; then
    UV_LOCK_TIMEOUT=30 clean_step uv Removed uv cache clean && touch "$UV_STAMP"
  else
    UV_LOCK_TIMEOUT=30 clean_step uv Removed uv cache prune
  fi
fi
command -v npm >/dev/null 2>&1 && clean_step npm garbage-collected npm cache verify
command -v pip3 >/dev/null 2>&1 && clean_step pip '' pip3 cache purge
command -v bun >/dev/null 2>&1 && clean_step bun '' bun pm cache rm
command -v pnpm >/dev/null 2>&1 && clean_step pnpm '' pnpm store prune
command -v pre-commit >/dev/null 2>&1 && clean_step pre-commit '' pre-commit gc
if command -v poetry >/dev/null 2>&1; then
  while IFS= read -r cache; do
    [ -z "$cache" ] && continue
    clean_step "poetry-$cache" '' poetry cache clear --all --no-interaction "$cache"
  done < <(poetry cache list 2>/dev/null)
fi

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
echo "=== UPGRADE-ALL SUMMARY ==="
printf '%s' "$SUMMARY"
[ -s "$CHANGES" ] && echo "CHANGES: $CHANGES"
echo "LOG: $LOG"
# If anything failed, surface the tail of the log to aid diagnosis.
if printf '%s' "$SUMMARY" | grep -q "FAILED"; then
  echo "--- last log lines (failures present) ---"
  tail_log
fi
echo "=== END SUMMARY ==="
