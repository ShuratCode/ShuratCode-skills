---
name: upgrade-all
description: >
  Run all routine local upgrades in one flow: Homebrew formulas and casks with cleanup, the
  Claude Code CLI, Claude Code plugin updates for every installed plugin (discovered from
  `claude plugins list`, so the set is never stale), npm global packages (no major bumps),
  uv tools and Mac App Store apps, then cache cleanup (uv, npm, pip, bun, pnpm, pre-commit,
  poetry, old Claude Code versions). Reports macOS updates, self-updating casks and new
  marketplace plugins without installing them, and collects changelogs for what upgraded.
  Use this whenever the user asks to "upgrade all", "full upgrade run", "upgrade brew and
  plugins", "maintenance upgrade", or to upgrade brew and the Claude Code plugins together.
allowed-tools:
  - Bash
  - Read
---

# /upgrade-all

All upgrade work is done by a single script so this skill only reads a short summary
instead of streaming every command's output (token savings).

## 1) Run the upgrade script

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/upgrade-all.sh"
```

The script runs, in order:

1. Homebrew: update, upgrade, cask upgrade, cleanup, autoremove. One `brew/<name>` line per
   package with its versions. Casks marked `auto_updates` are reported, not upgraded
   (`brew upgrade --cask --greedy-auto-updates <name>`).
2. Claude Code CLI: `claude update`. Then it deletes old versions in
   `~/.local/share/claude/versions`. It keeps the current one, the one before it, the one that
   ran before the update, any newer one, and any version a running process still uses.
3. Claude Code plugins: a discovery loop over `claude plugins list --json` that updates each
   plugin (`upgrade-all` self last), so no plugin is missed because a hardcoded list went
   stale. Plugins synced from claude.ai (`@synced`) are skipped. Then it reports plugins in
   this plugin's own marketplace that are not installed yet.
4. npm global packages: installs minor and patch bumps (`npm` itself last), only releases
   older than the cooldown (`--before`). A major bump is only reported, because it can break
   callers. For `0.x` a minor bump counts as major. Linked installs and a registry version
   that is not newer are skipped.
5. uv tools: `uv tool upgrade --all --exclude-newer`, with the same cooldown.
6. Mac App Store: `mas upgrade` needs root, so it runs only when `sudo -n` works without a
   password. Otherwise each outdated app is reported.
7. macOS: `softwareupdate -l` is reported, never installed.
8. Caches: `uv cache prune` (a full `uv cache clean` once every 30 days, tracked by a stamp in
   `~/.cache/upgrade-all`), `npm cache verify`, `pip3 cache purge`, `bun pm cache rm`,
   `pnpm store prune`, `pre-commit gc`, and `poetry cache clear` for each poetry cache. A
   tool that is not installed is left out.

The cooldown is `UPGRADE_ALL_COOLDOWN_DAYS` (default 7). A release newer than that waits for a
later run, so a bad or hijacked release has time to be pulled first.

It prints exactly one `=== UPGRADE-ALL SUMMARY ===` block and writes verbose per-step
output to a log file. When something upgraded, it also writes changelog excerpts to a
changes file and prints its path on a `CHANGES:` line.

## 2) Report the result

Read only the SUMMARY block from the script's stdout. Each line is
`component: STATUS — detail`, where STATUS is `UPGRADED`, `CURRENT`, `SKIPPED`, `FAILED`,
`AVAILABLE`, or `CLEANED`. Relay it to the user as a concise summary grouped by source: brew,
Claude Code, plugins, npm, uv, App Store, macOS, caches.

- An `UPGRADED` plugin line reads `old → new (id)`. Always relay both versions, for example
  "fresh-review 0.19.0 → 0.20.0". A `CURRENT` plugin line reads `version (id)`.
- A `SKIPPED — synced from claude.ai` line is expected, not a failure. The plugin is managed
  on claude.ai. Mention it in one short line, or group these lines together.
- A `marketplace: FAILED` line means the marketplace refresh failed, so the versions may be
  stale. Say so, so the user does not read "CURRENT" as "latest".

- If there is a `CHANGES:` line, read that file and tell the user what is new for each
  upgraded item, in a few short bullets per item. It holds the Claude Code changelog and each
  upgraded plugin's changelog, cut between the old and new versions.
- A `CLEANED` line says what a cache step removed. Group these in one short line.
- `cache/uv: SKIPPED — cache in use` is expected while an MCP server started with `uvx` runs:
  uv waits 30 seconds for its lock, then gives up. It is not a failure.
- Do **not** re-run the individual upgrade commands — the script already did everything.
- An `AVAILABLE` line is something the run found but did not install: a new marketplace
  plugin, an npm major bump, a self-updating cask, an App Store app that needs root, or a
  macOS update. The detail carries the command to run. Surface these so the user can
  decide; do **not** install them automatically.
- A tool that errors (offline, registry error, a failed re-check) gives a `FAILED` line, never
  `CURRENT`.
- If any line is `FAILED`, the script appends the tail of the log and a `LOG:` path.
  Mention the failure and, only if the user wants to dig in, read that log file with the
  Read tool.

## 3) Offer to sync vendored fresh-review consumers

Run this step **only when the SUMMARY `fresh-review` line is `UPGRADED`** (its version
actually moved). If it is `CURRENT`, `SKIPPED`, or `FAILED`, skip this section entirely.

Why this exists: the Claude Desktop app cannot execute typed `/plugin:command` slash
commands, so a team consumes fresh-review as a **git-committed project skill** at
`<repo>/.claude/skills/fresh-review/`, generated from this plugin by its `vendor.sh`. When
the plugin upgrades, those vendored copies are now behind and need re-generating.

**a) Resolve the freshly-installed `vendor.sh`.** Prefer the version-keyed cache, fall back
to a marketplace checkout or a local source clone:

```bash
VENDOR=""
CACHE="$HOME/.claude/plugins/cache/ShuratCode-skills/fresh-review"
if [ -d "$CACHE" ]; then
  vd=$(ls -1d "$CACHE"/*/ 2>/dev/null | sort -V | tail -1)
  [ -n "$vd" ] && [ -f "${vd}scripts/vendor.sh" ] && VENDOR="${vd}scripts/vendor.sh"
fi
for cand in \
  "$HOME/.claude/plugins/marketplaces/ShuratCode-skills/plugins/fresh-review/scripts/vendor.sh" \
  "$HOME/ShuratCode-skills/plugins/fresh-review/scripts/vendor.sh"; do
  [ -z "$VENDOR" ] && [ -f "$cand" ] && VENDOR="$cand"
done
echo "vendor.sh: ${VENDOR:-NOT FOUND}"
```

If `VENDOR` is empty, tell the user the generator could not be located and stop this
section — do not guess a path.

**b) Pre-suggest known consumers, then ask.** A repo is a consumer iff
`<repo>/.claude/skills/fresh-review/.fresh-review-version` exists. Discover candidates
(bounded depth; widen the roots to wherever the user keeps projects):

```bash
find "$HOME" -maxdepth 7 -type f \
  -path '*/.claude/skills/fresh-review/.fresh-review-version' 2>/dev/null \
  | sed 's#/.claude/skills/fresh-review/.fresh-review-version##'
```

Present any hits as suggestions, then ask the user which repo path(s) to sync — this is a
**repeatable** choice, and the answer may include paths the scan missed. **Never hardcode a
target** (e.g. vi-activate); always ask. If the user names nothing, skip.

**c) Vendor into each chosen repo, one at a time.** For each `<repo>`:

```bash
TARGET="$repo/.claude/skills/fresh-review"
OLD_STAMP=$(cat "$TARGET/.fresh-review-version" 2>/dev/null || echo "(none)")
bash "$VENDOR" "$TARGET"
NEW_STAMP=$(cat "$TARGET/.fresh-review-version" 2>/dev/null)
echo "stamp: $OLD_STAMP -> $NEW_STAMP"
git -C "$repo" status --porcelain -- .claude/skills/fresh-review
```

Report the stamp change and the touched files. If `git status` shows nothing, the copy was
already current — say so and move on.

**d) Offer a branch + commit per repo (leave the PR to the user).** Only if that repo has
changes, ask whether to commit them. On a yes:

```bash
git -C "$repo" checkout -b "chore/sync-fresh-review-$NEW_STAMP_VERSION"
git -C "$repo" add .claude/skills/fresh-review
git -C "$repo" commit -m "chore: sync vendored fresh-review to $NEW_STAMP"
```

(Use the version portion of the stamp for the branch name.) Do **not** push or open a PR —
tell the user the branch is ready and the PR is theirs to open. If the user declines, leave
the working tree changes in place for them to review.
