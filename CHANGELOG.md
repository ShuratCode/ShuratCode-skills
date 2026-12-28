# Changelog

## 0.39.0 — 2026-12-28

### `fresh-review` 0.25.0 → 0.26.0: the report says what a change does to stored data

When a change adds a database or a table, or changes a schema, the report now has a **Data changes** section.
For each change it says what the data is, if a fact is stored twice (where, and which copy leads), if the
design is clean, and if a table or columns on an existing table fit better.

- **A new isolated pass** reads the schema that already exists, not only the diff, because the second copy of
  a fact is in a table that the diff does not touch. It never connects to a database.
- **The schema is drawn before and after the change**: the changed tables, the tables they link to, and marks on
  the new, changed, and removed columns.
- **It runs only when there is a schema change**. A script looks for SQL and migrations, ORM models, dbt models, and new
  databases or tables in Terraform or CDK. Tests and docs do not count. The architecture pass reads the whole
  diff and starts the data review too when the script misses a change.
- **Iceberg tables have their own checks**: what keeps rows unique, partitions and small files, allowed type changes,
  writes that change the schema, and copies between bronze, silver, and gold. The script knows Spark, PyIceberg,
  the Java API, Glue, S3 Tables, and Snowflake Iceberg tables.
- **The answers are not findings.** They show even when nothing is wrong. A bad answer blocks only when it has
  a failure you can name.
- **A stack summary** keeps the data changes of every PR and says when two PRs change the same table.

## 0.38.0 — 2026-12-28

### `fresh-review` 0.24.2 → 0.25.0: a performance reviewer for Spark and other big-data code

- **It starts by itself.** `fr-data-detect.sh` finds changes to Spark, Glue, Iceberg, Delta, Hudi, Flink, Beam,
  Dask, Ray Data, dbt, or warehouse SQL. It reads the imports of the changed files, so a changed join counts
  even when its import is outside the diff. Tests, docs, and comment-only changes do not count.
- **Pass P** checks reads, shuffles and joins, recomputation, driver memory, row-by-row work, writes, and settings.
- **It uses sparkpilot when it is installed.** The pass reads sparkpilot's own Spark review checklist and its
  Iceberg notes. It does not run sparkpilot's job analysis. Without sparkpilot it uses a built-in checklist.
- **It does not guess sizes.** A cost that depends on a table size or a query plan goes to "Check before merge".
  A performance finding blocks only when the code shows a cost that grows with no bound.
- A re-review asks for the whole PR when the last review lost this pass.

## 0.37.3 — 2026-12-27

### `fresh-review` 0.24.1 → 0.24.2: the architecture tier stops for fewer changes

The architecture tier was `high` on 45% of first reviews, so the run often stopped for a go on a safe change.

- **`high` needs a named victim or a cost to undo.** A crossed boundary alone is not enough.
- **Additive changes are `medium`**: an optional field, a new endpoint, a read grant, one more caller of a
  trusted mechanism, a staging-only change. You still see the brief; the run does not stop.
- **Still `high`**: a new or split context, a breaking contract, a field that readers must obey, moved data
  ownership, a first link to an outside system, a new way to prove identity in production, and a migration
  that rewrites or deletes data. A switch that is off does not lower the tier.

On 20 saved diffs, `high` went from 12 to 3. A `medium` tier does not force Codex.

## 0.37.2 — 2026-12-27

### `fresh-review` 0.24.0 → 0.24.1: the mechanical risk marks fewer changes high

The mechanical `RISK` was `high` on 84% of first reviews, so almost every review forced a Codex pass.

- **Only shipped changes count.** Tests, docs, lockfiles, and unchanged context lines do not count.
  CI workflows, Terraform, and agent instruction files (`SKILL.md`, `CLAUDE.md`) always count.
- **Precise terms.** `SparkSession`, `schema_version`, and `token_analysis` do not match any more.
  Auth, credentials, payments, migrations, and IaC still do.
- **The size limit is 500 changed lines**, up from 300.
- **`RISK_REASON`** names the rules that fired. If the classifier fails, the risk is `high`.

On 138 saved diffs, `high` went from 83% to 49%. The architecture tier does not change.

## 0.37.1 — 2026-12-22

### `orchestrator` 0.4.0 → 0.4.1: match `fresh-review` 0.24.0

- **Stack mode runs its own reviews.** The orchestrator no longer says that you run stack units by hand
  and paste their lines.
- **The review verdict has no `**` marks.** The new report bolds the verdict, and the contract check
  does not accept the marks.

## 0.37.0 — 2026-12-22

### `upgrade-all` 0.7.0 → 0.8.0: more sources, cache cleanup and changelogs

The run covered only Homebrew and the plugins. Claude Code did not update itself, because the
desktop app sets `DISABLE_AUTOUPDATER`, and npm, uv and App Store apps went stale.

- **Claude Code CLI.** `claude update` runs before the plugins. Old versions are deleted. The
  current one, the one before it, the one before the update, newer ones and running ones stay.
- **npm, uv, App Store.** Minor and patch npm bumps install; major bumps are only reported.
  Linked npm installs are left alone. `uv tool upgrade --all` runs. `mas upgrade` runs when
  `sudo -n` works, else each app is reported.
- **Cooldown.** npm (`--before`) and uv (`--exclude-newer`) install only releases older than
  `UPGRADE_ALL_COOLDOWN_DAYS` (default 7).
- **Errors are FAILED.** A failed `npm outdated`, `uv tool list`, `mas`, `softwareupdate` or brew
  re-check gives a `FAILED` line, not `CURRENT`.
- **Reported only.** macOS updates and casks marked `auto_updates` (`--greedy-auto-updates`).
- **Cache cleanup.** uv prune (a full clean every 30 days), npm, pip, bun, pnpm, pre-commit and
  poetry caches.
- **What is new.** Brew lines name each package and its versions. The changelogs of Claude Code
  and each upgraded plugin, cut between the old and new versions, go to a `CHANGES:` file.

## 0.36.0 — 2026-12-22

### `fresh-review` 0.23.0 → 0.24.0: every review says what the change does, and stack mode runs the reviews

- **One report format.** Every review ends with one message that stands alone: the verdict, what the
  change does (Before, Now, Cost), the findings, and what to check before the merge. Low-risk reviews
  get the explanation too. The message is printed last, after the tree is restored and the run logged.
- **By-design findings and pass details move to `report.md`.** The message keeps a one-line footer.
- **Stack mode starts the sessions.** Give it several PRs, stacked or not, or a Slack link that names
  them. It starts one review session per PR, asks once for every architecture approval, merges the
  findings, checks that the PRs fit together, and sends one summary. Without session tools it still
  prints the handoffs.
- **One PR per review.** Small PRs are no longer grouped, and `FR_STACK_SMALL_LINES` is gone.
  `--since-pr` still reviews a range of PRs as one change.
- **A relayed approval names its sender.** A review takes a go from another session only when the
  message comes from the coordinator id in its handoff.
- **A re-review checks the fit again.** The new `fr-stack-refresh.sh` rebuilds each PR's packet at its
  current head, and the fit check runs again when one changed.
- **A stack with open reviews is not pruned** for up to seven days.
- **Fork PRs are never taken for a stack parent or child**, even when a branch name matches.
- **A late Codex result** that changes a finding reprints the whole report, not an addendum.

## 0.35.0 — 2026-12-22

### `orchestrator` 0.3.0 → 0.4.0: align with the Claude 5 prompting guides

Checked against Anthropic's Opus 5 and Fable 5.2 prompting guides and the context-engineering post.

- **Status on change, not on every note.** A status goes to Shaked when a stage's row changes, a nudge
  is refused, or he asks. A repeat `waiting` note is recorded and sends nothing.
- **Routine steps named in the child brief.** Reading code, tests, lint, builds, commits on the branch
  and messages to the orchestrator need no approval. Push, PRs, merges and posts still wait for Shaked.
- **A finishing-work block.** Children keep going on work that does not need Shaked and stop only for
  a real blocker.
- **Each rule stated once.** Repeated "never merge", "never answer for Shaked" and nudge lines are gone;
  the gate list and Step 5 hold them.
- **Most stages run in the orchestrator session.** Build, review, QA, harvest and ship run here, since
  each builds on the one before and every handoff loses context. Only spec and design on a large track
  start a child session, because they are long talks that end in Shaked's approval. Build moves to a
  child only on Shaked's go, when the context is near its limit. Subagents are for side work only.

## 0.34.0 — 2026-12-21

### `orchestrator` 0.2.0 → 0.3.0: small track runs in the orchestrator session

A ticket triaged `small` started a child session, but small work belongs in the session Shaked opened.

- **No child for small.** The orchestrator implements, tests, reviews and writes its own STAGE REPORT.
  A miss uses the nudge budget, and a second miss stops and asks Shaked.
- **Push stays a gate.** Push, the draft PR and Auto-fix wait for Shaked's words.

## 0.33.0 — 2026-12-20

### `orchestrator` 0.1.0 → 0.2.0: small, medium and large tracks

Every ticket ran all seven stages, even a one-line fix. Triage now reads the Asana ticket and
picks a track, and the pipeline no longer calls gstack.

- **Three tracks.** `small` runs one child session: implement, tests, `/fresh-review`, draft PR.
  `medium` runs build, review, qa and ship. `large` runs all seven stages. Shaked can override
  the pick with one word.
- **No gstack stages.** Design lists failure modes and an optional `test_matrix: done` instead of
  the plan reviews. QA uses the Browser pane. Ship pushes and opens a draft PR with `gh`.
- **Time per stage.** The state file has `started` and `done` columns, and
  `orc-state.sh metrics <ticket>` prints the time per stage and the total.

### `fresh-review` 0.22.1 → 0.23.0: no gstack paths

- **Removed:** the `--army` flag and Pass R, the ship gate, and the gstack review-log handoff.
- **Diagrams render with `mmdc` only.**
- **The preflight drops `HAS_GSTACK` and `CODEX_CFG`.**

### `upgrade-all` 0.6.2 → 0.7.0: no gstack step

The run upgrades Homebrew and the Claude Code plugins. The gstack upgrade step is gone.

## 0.32.2 — 2026-12-17

### `upgrade-all` 0.6.1 → 0.6.2: upgrade gstack with gstack's own command

Each run did `git stash` and `git reset --hard origin/main` in the gstack install and never
dropped the stash. One install collected 135 stashes, almost all of generated files.

- **`bin/gstack-upgrade` does the upgrade.** It is fast-forward only, never stashes or resets,
  runs setup and migrations, and refuses when a tracked file has a real edit.
- **The release channel is respected.** A team install follows gstack's `stable` branch. Before,
  the script always moved it to `main`.
- **Two generated files are restored before and after the upgrade:** `gstack/llms.txt` and
  `docs/context-bill.md`. Setup can rewrite them, and gstack then refuses the next upgrade.
- **Clear reasons.** `FAILED` shows gstack's own message. A live session that holds the install
  gives `SKIPPED`.

## 0.32.1 — 2026-12-02

### `fresh-review` 0.22.0 → 0.22.1: a plain security pass replaces `/cso`

gstack removed `/cso` in v1.104.0.0, so Pass B could not run. The preflight also checked for
`/cso` to decide whether gstack was installed, so every run reported reduced coverage and
`--army` refused to start.

- **Pass B is a plain security audit.** It is an isolated reading task, like Pass I, with no
  nested skill. Each finding must name a concrete harm and an exploit path. `RISK: high` widens
  the read to the trust boundaries the change reaches. gstack's own tests found that a plain
  audit request names more real advisories than `/cso` did.
- **The pass is logged as `security`.** Old run logs that say `cso` still count as the
  security pass in a re-review's coverage check.
- **`HAS_GSTACK` checks for gstack's `/review`.** It now gates only Pass R.

## 0.32.0 — 2026-11-22

### `worktree-cleanup` 0.1.0 → 0.2.0: clean up worktrees whose PR is merged

A worktree from a squash-merged PR was kept forever: its commits are on no remote, and a local
`.env` blocked it too.

- **Merged PR → `REMOVE`.** For a clean, unlocked worktree on a branch, the script asks
  `gh pr list --head <branch> --state merged`. If the PR head is the worktree's HEAD or contains
  it, the verdict is `REMOVE  PR #N merged`, even with unpublished commits or ignored files.
- **Still kept:** uncommitted changes, a lock, or a commit made after the merge.
- **Falls back** to the old rules when `gh` is missing or fails. `--offline` skips the lookup.

## 0.31.0 — 2026-11-17

### `orchestrator` 0.1.0: a pipeline orchestrator with completion contracts

The parent session relayed each child's turn note as "done", even when the child had stopped
early, cut the findings, or never ran the tests.

- **One child per stage.** The parent triages the ticket, picks a track, and starts each stage
  as a child session on `sonnet`. A stage starts only after the one before it is done.
- **Completion contracts.** Each child ends with a `STAGE REPORT` block. `orc-check.sh` checks
  it against the stage's fields in `references/contracts.md`: files exist, the commit resolves,
  tests pass, the verdict word is known, and the findings count matches. `waiting` and
  `blocked` reports skip the contract.
- **One nudge, then stop.** `orc-state.sh` keeps the stage table and the nudge count on disk.
  The first miss sends the same child the missing items; the second miss stops and asks you.
- **Status as tables.** Every message ends with the stage table, a fresh PR table, and a
  `Needs you:` line.
- **Gates stay with you.** Spec and design approval, high-risk architecture stops, findings to
  fix, learnings, push, merge, and any post wait for your words. fresh-review stack mode is
  unchanged.

### `everything` 0.5.0 → 0.6.0: add `orchestrator`

## 0.30.0 — 2026-11-11

### `fresh-review` 0.21.0 → 0.22.0: flag source-text tests

A test that reads production code as a string and asserts on that text passes when the behavior
breaks and fails on a harmless rename. No pass caught it.

- **Detector.** `fr-source-text.sh` scans added lines in test files for code read as text
  (`getsource`, `read_text`/`open`/`readFileSync` on a code file, `?raw` imports) next to a text
  assertion, and writes the candidates to `packet/source-text-tests.tsv`. Data reads (`.sql`,
  `.json`, `.yaml`), AST and grimp import guards, and CDK `Template` tests are left out.
- **Pass I decides.** It reports each real one with the behavior the test claims to guard and
  the behavior test that should replace it. A source-text test that guards permissions, auth,
  or money blocks; any other is a should-fix.

## 0.29.0 — 2026-10-22

### `fresh-review` 0.20.0 → 0.21.0: an architect-first review

The user reads architecture, not code. Every run explained the change and asked open questions
before any review, even when nothing in the architecture moved.

- **Risk tier first.** Pass U now sets one tier from the code alone. `low` (no architecture
  change) prints one line and runs the code review with no stop. `medium` (a change inside one
  bounded context) prints a brief and runs the code review in the same turn. `high` (a change
  across a boundary, or one that is hard to undo) prints the brief and waits for "go". An
  objection to the design ends the run with no code review. `--understood` skips the stop.
- **The brief.** A before and an after diagram in DDD language (bounded contexts, aggregates,
  services, events, stores, outside systems — no class, function, or file names), rendered in
  Excalidraw; at most two paragraphs on what changed; and, when the UI changed, the screenshots
  from the PR description. The app is still never launched. `fr-ui-images.sh` downloads images
  from GitHub's attachment hosts only and keeps only real image files.
- **Diagram PNG fix.** `fr-diagrams.sh` rasterized Mermaid's SVG directly, which drew flowcharts
  as black boxes with no labels. The PNG now comes from the Excalidraw scene when it is editable,
  and from `mmdc` otherwise (bounded-context subgraphs import into Excalidraw as one image).
- **Plain findings.** Chat shows the verdict and one plain sentence per finding, with a link to
  the location. The diffs and the comment list moved to `report.md`. On your own branch the
  review ends with an offer to fix the findings.
- **Removed.** The understanding check and its questions, the class, sequence, and flow
  diagrams, the alternatives list, and Pass K (its `low`/`med`/`high` class is now the tier). A
  high tier makes Codex a must (`CODEX_REASON=tier`).
- **Run log** `schema:14`: `architecture.tier`, new gate values (`auto`, `shown`, `rejected`),
  `ui` replaces `ui_preview`. See `DESIGN.md`.

## 0.28.1 — 2026-10-13

### `upgrade-all` 0.6.0 → 0.6.1: parse the plugin list as JSON, skip synced plugins, show versions

The daily run showed three `precedence: FAILED` lines and two `@synced` FAILED lines, and the
UPGRADED lines had no versions.

- **JSON discovery.** The plugin list now comes from `claude plugins list --json`. The text
  parse read the last word of each line with `@`, so the "Synced from claude.ai" warnings
  became a fake `precedence` id. The text fallback (no jq) now accepts only `❯ name@marketplace`
  lines.
- **Synced plugins.** `@synced` plugins come from the claude.ai account and cannot be updated
  here. Each loaded one gets `SKIPPED — synced from claude.ai, manage it there`. A synced
  plugin that a local install shadows gets no line.
- **Versions.** `UPGRADED — 0.19.0 → 0.20.0 (fresh-review@ShuratCode-skills)` and
  `CURRENT — 0.20.0 (id)`. The skill now relays both versions.
- **Stale marketplace.** A failed `claude plugins marketplace update`, or a per-plugin
  "marketplace not refreshed" warning, adds `marketplace: FAILED — refresh failed …, versions
  may be stale`. Before, this showed only in the log.
- **Not done: per-plugin CHANGES lines.** The marketplace clones are shallow (one commit), so
  a commit list needs a network fetch on each run, and the CHANGELOG formats differ per
  marketplace.

## 0.28.0 — 2026-10-12

### `fresh-review` 0.19.0 → 0.20.0: a smaller skill file

SKILL.md was 179k characters, and every run loaded all of it. Most of it was for modes and
passes the run did not use, or explained design choices to a maintainer.

- **Mode and pass rules on demand.** Stack mode, pr-remote, re-review (with Pass F), Pass K,
  Pass R, Pass W, Codex, and the run-log shape moved to `skills/fresh-review/references/`. A
  step reads a file only when the run needs it. SKILL.md is now 103k; a default review of your
  own branch reads only `run-log.md` on top, at the end.
- **Design reasons out of the run.** The "why" sections and the run-log schema history moved to
  `DESIGN.md`, which no run reads. SKILL.md keeps each rule in one line.
- **Fewer repeats.** Failure modes that repeated a step were dropped, and the Configuration list
  was cut to what the Modes section does not say.
- **Vendoring.** `vendor.sh` copies `references/*.md` and rewrites their plugin-root paths too.

## 0.27.1 — 2026-10-11

### `second-brain` 0.1.1 → 0.1.2: topic and vocabulary hygiene in brain-lint

- **Topic hygiene scan.** Lint reports unused, near-duplicate, and one-sided `Topics` options,
  type tags that repeat database membership, wiki rows with no `Topics`, and the option count per
  database with a warning above 90 (the API cannot add options past 100).
- **Open-vocabulary selects.** The same checks cover Reading `Feed`, Podcasts `Show`, Watch
  `Channel`, and Places `Region` and `Type`.
- **Safe topic merges.** Re-tag rows with `notion-update-page`. Never delete an option or rewrite
  an option list with `ALTER COLUMN SET`. Shaked deletes the empty options in the UI.
- **Pipeline drift.** Done Podcasts or Watch rows with no Listened/Watched date are reported.

## 0.27.0 — 2026-10-11

### `fresh-review` 0.18.1 → 0.19.0: a flow diagram with the decisions

The sequence diagram shows the happy path only. A reader could not see where the system makes a
choice, or what happens on the other branch.

- **Third diagram.** Pass U now also writes `FLOW_DIAGRAM`: a Mermaid `flowchart TD` from the
  trigger to each outcome. Decisions are diamonds with labeled exits. New and changed nodes are
  marked. At most ~12 nodes and ~4 decisions; `none` when the flow has no real decision.
- **Rendered like the others.** `fr-diagrams.sh` renders `flow.mmd` in Excalidraw, with `mmdc` as
  the fallback. The run shows it under **Decisions**, after the sequence diagram.
- **Log.** `architecture.diagram` is now a comma-separated list (`class,sequence,flow`). Read an
  earlier `both` as `class,sequence`.

## 0.26.1 — 2026-10-07

### `fresh-review` 0.18.0 → 0.18.1: diagrams show in the app

The class and sequence PNGs opened in macOS Preview. When a user rule blocked `open`, the run
printed only the PNG paths. Those paths are under `.git/worktrees/`, outside the session folder,
so the desktop app could not open them, and the user saw no diagrams.

- **Shown in the app.** The orchestrator sends each PNG with `SendUserFile` and
  `display: "render"`: the class diagram first, then the sequence diagram. Nothing opens Preview.
- **Terminal.** `imgcat` when the user asks for the terminal. In a plain CLI session without
  `SendUserFile`, the run prints the paths and says once that `imgcat` shows them.
- **Token rule kept.** `SendUserFile` does not put the image in the orchestrator's context, so the
  rule against opening a PNG with Read still holds.

## 0.26.0 — 2026-10-06

### `fresh-review` 0.17.0 → 0.18.0: Excalidraw diagrams

The class and sequence diagrams were Mermaid PNGs only. They now follow the user's diagram rules:
Excalidraw first, Mermaid as the fallback.

- **Excalidraw render.** `scripts/fr-diagrams.sh` uses gstack's offline `/diagram` pipeline. Each
  diagram becomes an editable `.excalidraw` file, an SVG, and a PNG.
- **Fallback.** No gstack bundle, no `bun`, or a render error → `mmdc`. Both fail → the Mermaid
  fence goes to chat.
- **Shown in Preview.** The PNGs open with `open`. `SendUserFile` only where `open` does not exist,
  and `imgcat` when the user asks for the terminal.
- **Class diagrams.** Excalidraw imports them as one image. The run says so.

## 0.25.0 — 2026-10-05

### `fresh-review` 0.16.0 → 0.17.0: a pinned model for each subagent

Every subagent ran on the session's model, so an Opus session ran every pass on Opus. The
passes that find blockers need depth. The rest are bounded checks.

- **Per-pass models.** `scripts/fr-models.sh` holds the table. Explain (U), implementation (I), and
  security (B) run on Opus. Lattice (A), risk (K), static-analysis (W), and fix check (F) run on
  Sonnet. The Codex compactor (X) runs on Haiku. The review army (R) inherits.
- **Carried in `state.env`.** Preflight writes `MODEL_<pass>` and prints `SUBAGENT_MODELS`.
  SKILL.md sets `model` on each Agent call from them.
- **Override.** `FR_MODEL_<pass>=sonnet` changes one pass for one run.
- **Orchestrator.** It cannot change its own model. SKILL.md says to run it on Sonnet.

## 0.24.1 — 2026-10-04

### `second-brain` 0.1.0 → 0.1.1: detect false stamps, fix the shared-context path

On 2026-10-02 the capture bot stamped `Ingested` on a Podcasts row that had no Literature row. The
row looked ingested, but the wiki had nothing from it.

- **False-stamp check.** brain-sweep and brain-lint read each raw database's stamped view in view
  mode and report rows with a `keep` or `reference` verdict and an empty `Literature`. They never
  clear a stamp. `skip` rows are fine.
- **Watch → `Blocked`.** brain-sweep and brain-lint report blocked videos, the same rule as
  Podcasts. If the view does not exist yet, they say so.
- **Shared-context path.** Every skill now points to `../../references/brain-context.md`, which
  resolves from the skill folder in the repo and in the plugin cache.
- **Rows mode is metered too.** brain-context says to use view mode for anything bulk. SQL and rows
  mode share one Free-plan quota.
- **brain-watch.** The Literature relation is `Raw (Video)`. `Source type` = `video` already exists.
  The Discuss path sets `Has notes` once that property exists. The Handbook now documents Watch
  (changelog 2026-10-04), so brain-watch and `/sb-watch` point to Handbook §3 (Watch) and §4 (Video
  capture flow) instead of applying the Podcasts rules by analogy.

## 0.24.0 — 2026-10-01

### `fresh-review` 0.15.1 → 0.16.0: a high-level explanation, two diagrams, and questions about the change

The vi-hub reviews of the last two days showed two problems. The explanation was too detailed: it
named functions, tables, and tuning values that only make sense after reading the code. And the
check questions asked about races, failure modes, and why one detail was picked — they tested whether
the user could find bugs, not whether they knew what the change is.

- **The explanation is high level.** Pass U writes for an engineer new to the project. A new first
  section, **The system in brief**, says what this part of the project is and what it is for. The
  other sections use domain words only: no function names, file paths, edge cases, or tuning values.
- **Two UML diagrams.** Pass U now draws a class diagram of the main parts and a sequence diagram of
  the main flow, from trigger to outcome. Both are small (about 8 boxes, about 6 participants). Each
  renders to its own PNG. The log's `architecture.diagram` can now be `both`.
- **The check asks what the change is.** The questions ask what the change does, what starts it, the
  role of the main new part, and why it is needed. A reader of the explanation can answer them from
  it alone. They never ask about edge cases, races, or failure modes — finding those is the review's
  job.

## 0.23.1 — 2026-09-29

### `fresh-review` 0.15.0 → 0.15.1: the review reads like a chat reply

The review output was not consistent. Some runs printed the whole review in one code block, others
printed normal text, because Step 8 showed the report shape as a fixed-width block.

- **The review is a normal chat reply.** A short verdict sentence, then bullets with bold labels, in
  full short sentences. Only the `diff` blocks are code blocks.
- **Every `file:line` is a link.** In pr-remote the link points to the file under `SOURCE_ROOT`.
- **The same rule covers the change explanation (Step 4.8b) and the Codex addendum.** The `mermaid`
  fallback and the stack handoffs stay in code blocks, since they are code to copy.

## 0.23.0 — 2026-09-29

### `fresh-review` 0.14.0 → 0.15.0: understand the change first, then a leaner review

The vi-hub run log (69 runs) showed a median run of 24 minutes. gstack's `/review` army took a median
14 minutes (max 35), lattice 5.5 (max 28), and `/plan-eng-review` 6. Triage put ~7 findings per run in
"real bug", and 633 findings in by-design, noise, or misread. Every blocker came back as a re-review, so
PRs went through several loops. The explanation of the change was a flow diagram and one paragraph,
and the stop asked "approve or reject".

- **The understanding gate replaces the architecture gate.** One isolated pass (Pass U) explains the
  change from the code alone: what the user sees or what the system does now compared with before,
  how it fits the existing system, a UML diagram (class diagram for new components or classes,
  sequence diagram for a rerouted flow), and the alternatives. Then a short discussion, and one or two
  open questions. The user answers in their own words and the skill judges the answer against the
  key points. "Yes, I understand" is not an answer. `--understood` skips the check (`--arch-approved`
  still works). Trivial changes, and a re-review with no new parts, skip the questions.
- **`/plan-eng-review` (Pass E) and the narrative pass (Pass N) are gone.** Pass U does both jobs.
- **A new implementation pass (Pass I).** A direct read, no nested skill: correctness, contracts,
  migrations, performance, and readability of the changed lines.
- **Lattice runs only when the feature has a lattice context.** `fr-lattice-detect.sh` matches a doc
  under `.lattice/{contexts,context,requirements,designs}` by its `branch:` frontmatter, by the changed
  files it names, or by the diff touching it.
- **The review army is opt-in.** Pass R runs in pr-remote only with `--army`. It carries over to stack
  handoffs like `--codex`.
- **Every finding shows its code.** Passes return a `diff` block under each finding (at most 12 lines),
  and chat prints it under each blocker and should-fix finding.
- **Comments to drop.** `fr-comments.sh` lists every comment and docstring the diff adds, leaving out
  tool directives (`noqa`, `type: ignore`, `eslint-disable`, license headers, shebangs).
- **A blocker needs a failure.** Bucket 1 now needs a stated failure (input or state → wrong result)
  that triage checked. A real cost with no failure goes to a new bucket 5, SHOULD FIX, which does not
  block. On a re-review, a finding in code the last review already saw is at most SHOULD FIX. Passes
  report at most 10 findings. Noise and misread findings are one count line in chat.
- **Token rule.** The orchestrator never opens a rendered PNG and never re-reads SKILL.md. Past runs
  spent 370k tokens on those two.
- **Run directories no longer collide.** Two runs that started in the same second shared one run
  directory, so one run could read the other's `delta/` files. Preflight now adds a `-<n>` suffix.

Run-log schema bumped to `schema:13` (`lattice_context`, `army_requested`, `comments`,
`triage.should_fix`, gate values `waived` and `trivial`, and the `understanding` and `implementation`
passes). `fr-delta.sh` counts coverage from the passes a schema-13 run should have had.
`tests/test-comments.sh` and `tests/test-lattice-detect.sh` are new. `tests/test-arch-gate.sh` covers
the new gate values and flags, and `tests/test-stack.sh` covers `--army` carry-over.

## 0.22.0 — 2026-09-24

### `fresh-review` 0.13.0 → 0.14.0: `--delta` no longer falls back to a full review in silence

A re-review of PR 3148 ran as a full review, and asked again about an architecture the user had
approved an hour before. The first review ran from the desktop app's session snapshot of the plugin,
which was still 0.12.0 and had no record step. So there was no record, `fr-delta.sh` said
`no_prior_review`, and the skill ran the whole PR again.

- **The run index is a fallback.** With no record, `fr-delta.sh` uses the newest `runs.jsonl` entry of
  a finished pr-remote review of the PR, when its head and merge-base are still in the repo. The
  earlier blockers come from that run's `findings.tsv` (bucket 1) when its run directory is still
  there. A new `DELTA_SOURCE` line says `record` or `runs_index`.
- **An explicit `--delta` asks and does not run the full review on its own.** A new outcome, `DELTA: ask`, covers three
  cases: no earlier review (full review or stop), an earlier review that lost a lens, and an earlier
  review whose blockers are unknown (only the changes, with the gap named, or the whole PR). The
  script runs again with `--choice delta|full`. With no answer possible, the run stops.
- **An approved architecture carries over.** The record keeps the gate (`arch_gate`) and the approved
  decisions (`reviews/<key>.architecture.md`). Pass D reads them and marks each decision `new` or
  `seen`. When all are `seen`, the gate is `carried`: no Pass E, no question.
- **The running version is visible.** Step 0 prints `FR_PLUGIN_VERSION` from the loaded root, and
  prefers the Skill tool's base directory as the root. Preflight prints `PLUGIN_VERSION`,
  `PLUGIN_INSTALLED`, and `PLUGIN_STALE` (a session snapshot older than the install), and the run log
  records `plugin_version`.

- **The fallback trusts only local run data.** Run directories are looked up in the report dir and
  in each worktree's git dir, never inside a PR worktree. Symlinked files are ignored. Stack-unit
  entries are skipped, and the newest entry whose commits still exist wins. Coverage counts only the
  lens passes: a missing review army means reduced, and a failed narrative pass does not. A clean
  earlier review (a header-only `findings.tsv`) has zero blockers, not unknown ones.
- **Approval survives edge cases.** A record from 0.13.0 takes its gate from the run index. A delta
  whose Pass D failed keeps the earlier approval. A carried gate keeps the earlier decisions without
  duplicating them, and prints each `seen` match.

Run-log schema bumped to `schema:12` (`plugin_version`, `delta.source`, the `carried` gate).
`tests/test-delta.sh` covers the run-index fallback, the ask and choice flow, the carried gate, and the
version lines; `tests/test-arch-gate.sh` covers `carried`.

## 0.21.0 — 2026-09-24

### `fresh-review` 0.12.0 → 0.13.0: re-review only the delta

After a first review and the author's fixes, a re-review now looks only at what changed since the
last review. It works for PR reviews (`--pr`) and stack units.

- **New flag, `--delta`.** Triggered by "re-review PR 42", "review PR 42 again", or "review the fixes
  on PR 42". It needs `--pr`.
- **Every finished PR review is recorded.** A new script, `fr-review-record.sh`, writes the reviewed
  PR head, its merge-base, the verdict, and the open blockers to `<git-common-dir>/fresh-review/reviews/`.
  Refs under `refs/fresh-review/reviewed/` keep both commits alive after a force-push. A combined
  stack unit has its own record (`pr-<top>-since-<bottom>`).
- **The delta holds the author's changes only.** A new script, `fr-delta.sh`, replays the PR as it was
  at the last review onto the PR's current base, and diffs that against the new head. A rebase or a
  merge of `main` does not add `main`'s changes to the delta. Codex and `/review` see the same delta.
- **Earlier blockers are checked.** A new isolated pass, Pass F (fix check), reads the last review's
  blockers and the current code, and reports the ones still open. An open one stays a blocker.
- **Safe fallbacks.** A full review, with the reason, when there is no earlier review, the record is
  corrupt or its refs disagree, the earlier review lost a lens (reduced coverage), the old PR no longer
  applies to the new base, or a rebase changed nothing but earlier blockers are open. The run stops and
  says so when nothing changed: the same head and base, a push that cancels out, or a rebase with no
  open blockers.
- **Risk carries over.** A re-review of a high-risk PR stays high risk, so Codex and
  `/cso --comprehensive` still run on a small fix.
- **The record is written in one transaction** (both refs together) and validated, and each blocker
  keeps the finding's words exactly as the pass wrote them.
- **An earlier blocker stays a blocker** unless a fix is cited, a maintainer dismissed it in the PR
  discussion, or it is shown to be a misread.
- **Stack mode.** The orchestrator writes a re-review handoff per unit (`unit-<k>-rereview.md`, the
  handoff plus `--delta`) and prints it when you ask to re-review a unit.

Run-log schema bumped to `schema:11` (an optional `delta` object and an optional `fix-check` pass).
New test `tests/test-delta.sh` (fast-forward fixes, rebase with a fix, rebase only, conflict, no new
commits, record handling); `tests/test-stack.sh` covers the re-review handoff and the unit key.

## 0.20.0 — 2026-09-24

### `fresh-review` 0.11.0 → 0.12.0: stack mode — an orchestrator for PR stacks

Given a stack of PRs instead of one PR, fresh-review now plans the reviews instead of running one.

- **New mode, `--stack "<refs>"`.** Triggered by the word "stack" or by two or more PRs. One ref is
  enough: the script finds the rest of the stack from the base branches of the open PRs. It stops at a
  fork and says where.
- **Analyze, then decide.** A new script, `fr-stack.sh`, measures each PR on its own delta, with the
  same packet script and risk rule as a review. It then groups the PRs, bottom to top, into review
  units. A PR joins the unit below it only when it is linked to it, nothing in the pair is high risk,
  the combined diff is not high risk, and it is small (80 lines, `FR_STACK_SMALL_LINES`) or shares at
  least half its files. A high-risk PR is always reviewed alone. Every decision has a one-line reason.
- **One handoff per unit, printed in chat.** The orchestrator prints the plan and one handoff prompt
  per unit, ready to copy. You open a new session for each unit and paste its handoff, so you control
  where and when each review runs. The skill never starts a session itself. It reviews no code.
  Handoffs carry scope and mechanics only — never PR titles or a summary — so each review producer
  stays blind to the author's claims and to the other units.
- **Progress comes back to the orchestrator.** Each unit's review ends with a `STACK REPORT` line.
  You paste it into the orchestrator session, and a new script, `fr-stack-status.sh`, records it and
  prints the stack's status and overall verdict: `REQUEST-CHANGES` as soon as one unit has it,
  `pending` until every unit reports, then the weakest unit's verdict. A unit can be reported again
  after fixes.
- **A stack of one PR is reviewed right away,** in the same session, as a normal `--pr` review.
- **`--pr <top> --since-pr <bottom>`** reviews a combined unit as one pr-remote change: the diff runs
  from the bottom PR's base to the top PR's head. `fr-pr-context.sh` gathers the description,
  discussion, and static-analysis findings of every PR in the unit, so Pass W checks them all.

Run-log schema bumped to `schema:10` (a `mode: "stack"` orchestrator entry and an optional `stack`
object on each unit's review). New test `tests/test-stack.sh` (plan, handoffs, and status tracking); `tests/test-pr-context.sh` covers a
two-PR unit.

## 0.19.0 — 2026-09-24

### `fresh-review` 0.10.0 → 0.11.0: architecture first, then implementation

Every run now reviews architecture before implementation. A new Step 4.8 runs before any other
reviewer.

- **Pass D decides first, alone.** It is the first reviewer of the run and launches in its own
  message, with nothing else running. One isolated subagent reads the diff and answers one question: does this
  change make architecture design decisions? It counts new or removed components, changed
  dependencies, new external dependencies, new or changed contracts, moved ownership, and new
  cross-cutting mechanisms. Bug fixes, boundary-keeping refactors, tests, and docs do not count. When
  unsure, it answers no.
- **When it finds some, the user sees the architecture.** A rendered Before/After Mermaid diagram,
  with the pros and cons of each decision.
- **Pass E runs `/plan-eng-review` report-only in a subagent.** Scope Challenge and the Architecture
  section only, non-interactive, blind to design docs and PR context, and without writing gstack's
  review log (so ship's Eng Review row is not marked done for a non-final diff). Its findings are
  shown at the gate and triaged later with the rest, tagged `eng-review`.
- **Hard stop, then implementation.** The skill asks once and stops until the user answers. A new
  script, `fr-arch-gate.sh`, is Step 5's first action: it keeps the fan-out closed until `state.env`
  records an approval (or no decisions, a failed detector, or `--arch-approved`). Approve runs the usual
  fan-out. Reject stops with `DO-NOT-COMMIT` (pr-remote: `REQUEST-CHANGES`). When no one can answer,
  the run stops as `ARCH-PENDING` and never assumes approval.
- **`--arch-approved`** skips the gate — for a re-run after approving, or when the architecture is
  already agreed.

### `fresh-review`: Codex is a must on high-risk diffs

- When `fr-packet.sh` classifies `RISK: high`, it now turns Codex on itself (`CODEX_REQUESTED=1`,
  `CODEX_REASON=risk`). In `pr` mode, a Pass K `high` on a normal diff does the same after the fan-out.
- A required Codex has no join budget: the verdict waits for it. When `codex` is missing or fails on a
  high-risk run, chat says so in a loud reduced-coverage line.

Run-log schema bumped to `schema:9` (adds `codex_reason`, an `architecture` object, and optional
`architecture` and `eng-review` passes). New test `tests/test-arch-gate.sh` covers the gate script and
the high-risk Codex rule; `tests/test-review-mode.sh` covers the new preflight flag.

## 0.18.0 — 2026-09-22

### `upgrade-all` 0.6.0: discover installed plugins, surface uninstalled ones

The Claude-plugins step no longer works off a hardcoded list of seven plugins. That list had
already gone stale — `second-brain`, `pull-all`, `vault-tools`, `worktree-cleanup`, and others
were installed but never updated because they were not named.

- **Discovery loop.** The step now enumerates every installed plugin from `claude plugins list`
  and updates each one (`upgrade-all` updates itself last). The set can never go stale again.
- **Uninstalled plugins surface.** After updating, the script diffs `claude plugins list
  --available` against what is installed and reports any plugin available in its own marketplace
  but not installed yet — as a new `AVAILABLE` summary line carrying the `claude plugins install`
  command. A newly published plugin now shows up instead of staying invisible. The report is
  scoped to this plugin's home marketplace, so the third-party catalog does not flood the summary,
  and needs `jq` (it degrades to a `SKIPPED` line when `jq` is absent).

## 0.17.0 — 2026-09-17

### `fresh-review` 0.9.2 → 0.10.0: PR-context triage, static-analysis follow-through, and a lean PR output

Three changes, all keyed on the review subject having a PR — resolved by number/URL in pr-remote, and
now auto-discovered from the current branch's open PR in the other modes. None of them relaxes the
isolation the skill is built on: the critics and the narrator still read only the packet.

- **Static-analysis follow-through (Pass W).** When the PR gate posts findings from a static-analysis
  tool (Wiz, Snyk, SonarCloud, CodeQL, Semgrep, Trivy, and similar), a new non-isolated pass checks
  each one against the code: a finding counts as handled if it was **fixed in the diff**, **suppressed
  in code** (an inline ignore directive), or **dismissed in the PR thread** (a human reply or the tool
  marking it resolved). Anything still present with none of those becomes a **blocker** under a new
  static-analysis floor in triage — it cannot be waved to noise on judgment alone. Chat gains one line:
  `static analysis (wiz): N raised — X fixed, Y suppressed, Z dismissed, W unaddressed`.
- **PR context feeds triage, not the passes.** A new Step 4.7 (`fr-pr-context.sh`) gathers the PR
  description, human discussion, and bot findings into a producer-only `pr-context/` directory. Triage
  uses it to avoid re-raising a finding the thread already dismissed and to let a "by design" cite a
  decision recorded on the PR. The isolated passes are forbidden to read it — `pr-context/**` is on the
  isolation contract's forbidden list, and a narrator that reads it is discarded, not downgraded.
- **Lean PR-mode chat output.** PR mode now prints only what was asked for: the **rendered graph** (no
  longer the graph *and* its Mermaid source — the fence is a fallback for when `mmdc` is unavailable),
  a **one-paragraph summary**, the **verdict**, and the **comments**. The risk-factor breakdown, the
  full narrative sections, the pass inventory, the UI-preview note, and the structural-coverage
  boilerplate move to `report.md`; a single `⚠ reduced coverage` line stays in chat only when a pass
  actually failed or was unavailable.

Run-log schema bumped to `schema:8` (adds `pr_context`, `static_analysis`, and an optional
`static-analysis` pass). New regression test `tests/test-pr-context.sh`.

## 0.16.0 — 2026-09-16

### New plugin `second-brain` 0.1.0: the vault skills, ported to Notion

Shaked moved his Obsidian second-brain vault to Notion (workspace "Second Brain", with an **Agent
Handbook** page that replaces `AGENTS.md` as the single source of truth). This ports the `vault-tools`
operations to the Notion model. The old `vault-tools` plugin stays as-is for the frozen Obsidian repo.

Eight `brain-*` skills, each with a desktop-executable command wrapper. Every skill starts the same
way: a **workspace guard** (`notion-fetch id:self`; refuse if the account is the `@vi.co` work
workspace) and a **live fetch of the Agent Handbook**, which wins over anything in the skill. Shared
IDs and guardrails live in `references/brain-context.md`.

- **`brain-ingest`** — article/PDF/source → Literature row + atomic Zettels; sweep the `Awaiting
  ingest` views or a pointed source. (ports `vault-ingest`)
- **`brain-query`** — answer from the workspace with row citations; keyword search only (no semantic
  search on the Free plan); says so when there's no confident answer. (ports `vault-query`)
- **`brain-lint`** — health report of duplicates, orphans, stale content, and pipeline drift; proposes,
  never edits. (ports `vault-lint`)
- **`brain-book-note`** — bibliographic metadata on Books rows only; never reading or curation. (ports
  `vault-book-note`)
- **`brain-book-digest`** — a read book's `## Notes` → Literature + Zettels; hard-stops on empty notes.
  (ports `vault-book-digest`)
- **`brain-podcast`** — capture + source-ladder ingest; hard-stops on show-notes-only. (ports
  `vault-podcast`)
- **`brain-watch`** — NEW. Video/talk twin of `brain-podcast` for the 🎥 Watch database. Watch is not
  yet in the Handbook, so the skill proposes an amendment rather than editing it.
- **`brain-sweep`** — NEW. Weekly pipeline heartbeat replacing the Free-plan's missing automations:
  reads the ingest queues, drafts takeaways, and hands off to the ingest skills; never writes the wiki
  itself.

`vault-route` was intentionally not ported — Notion's Capture (Web Clipper writes straight to Reading)
replaces the inbox-sweep. Registered in the marketplace and added to the `everything` meta-plugin
(0.4.0 → 0.5.0).

## 0.15.2 — 2026-09-15

### `fresh-review` 0.9.1 → 0.9.2: disable git hooks for the review's own git operations

Fresh-review runs git commands against untrusted content — the branch or PR under review — and two of
them fire a hook on the reviewer's host before any review starts. Both are now run with
`-c core.hooksPath=/dev/null`, which disables hooks for that one invocation only, without touching the
repo config or leaking into the new worktree.

- **`fr-checkpoint.sh` — the reproducing RCE.** The WIP checkpoint commits with `git commit --no-verify`.
  `--no-verify` skips `pre-commit` and `commit-msg` but **not** `prepare-commit-msg`. A reviewer with
  `core.hooksPath` pointing at an in-repo dir (a committed `.githooks`, husky) who reviews a
  locally checked-out untrusted branch that ships an executable hook there runs it during the checkpoint.
- **`fr-pr-resolve.sh` — post-checkout on PR materialization.** `git worktree add` runs the
  `post-checkout` hook. A relative `core.hooksPath` resolves against the invoking worktree, so a reviewer
  whose checkout carries such a hooks dir has that hook fire as a side effect of materializing the PR
  head — before the diff is even read.
- **Regression suite `tests/test-hook-isolation.sh`.** For each vector it first proves the hook is live
  under the plain git command (a positive control), then asserts the fresh-review script leaves it
  unfired while still committing the checkpoint / resolving the PR. Verified against git 2.55.0.
- Separate from the 0.9.0 UI-launch removal and the 0.9.1 plugin-root fix, which touch different files.

## 0.15.1 — 2026-09-15

### `fresh-review` 0.9.0 → 0.9.1: stop depending on an ambient `CLAUDE_PLUGIN_ROOT`

Every script call in the skill is composed as `bash "${CLAUDE_PLUGIN_ROOT}/scripts/fr-*.sh"`. Claude
Code exports `CLAUDE_PLUGIN_ROOT` into a plugin's own commands and hooks, but **not** into the
ad-hoc Bash-tool shell the skill body drives once the Skill tool has loaded `SKILL.md` — and each
Bash-tool call is a fresh shell. In a real run the variable was empty, so every invocation collapsed
to `bash "/scripts/fr-*.sh"` and the orchestrator had to set the root by hand for each call. This
makes the root resolve deterministically instead.

- **New Step 0 — bootstrap.** Before Step 1, the orchestrator resolves the plugin root when the
  ambient variable is unset/empty, from an ordered candidate list: this repo's checkout (dev /
  worktree), the marketplace clone, then the highest-versioned entry in the version-keyed cache —
  first directory that actually holds `scripts/fr-preflight.sh` wins. On `UNRESOLVED` the run stops
  with a clear message instead of failing one call at a time.
- **`fr-preflight.sh` records the root it ran from** (self-resolved via `BASH_SOURCE`) into
  `state.env` and prints it as `PLUGIN_ROOT`. Every later step already sources `state.env` before its
  script call, so the root is restored into each fresh shell — the root is resolved once, not
  threaded by hand.
- **Vendoring is preserved.** `vendor.sh` strips the plugin-only Step 0 block before rewriting
  `${CLAUDE_PLUGIN_ROOT}/scripts/` references to repo-root paths, so a vendored consumer copy still
  contains zero `CLAUDE_PLUGIN_ROOT` and resolves its scripts from the repo root. The vendor test
  suite is unchanged and passes.

## 0.15.0 — 2026-09-15

### `fresh-review` 0.8.0 → 0.9.0: pr mode gets a diagram, a risk class, and a UI-touch note

`pr` mode used to answer *what does this change do* with a wall of prose. Three additions make that
answer faster to read and put the stakes and the visible surface next to it. All three are `pr` mode
only — the default pre-commit run stays two-pass and lean.

- **Pass N now draws the flow.** The narrator leads with a single Mermaid **sequence or flow diagram**
  of the changed path, in the repo's own DDD vocabulary, and keeps only the short annotation sections
  (headline, new/changed rules, boundaries, NOT-IN-THIS-CHANGE, and the title-mismatch line). The
  prose "WHAT CHANGED" / "LIFECYCLE" walls are gone — the diagram carries the flow. A tooling-only
  change returns `DIAGRAM: none` rather than an invented diagram. Rendered to PNG via `mmdc` when it
  is on `PATH`; otherwise printed as a fenced block. Same isolation as before, so a diagram the pass
  declined to draw is never hand-fixed with producer knowledge.
- **New Pass K — risk.** A dedicated isolated subagent classifies the whole change `low` / `med` /
  `high` by blast radius, reversibility, security/data surface, coupling, operational surface, and
  test coverage — the overall class is the *worst* live factor, not an average. gstack ships no
  change-level risk framework (its `/review` scores per-finding confidence), so this uses
  fresh-review's own rubric, documented in the pass. The class shows in the verdict header and the
  pass line; the mechanical `RISK` (`normal`/`high`) is unchanged and still gates `/cso` depth.
- **New Step 4.6 — UI presence check (never launches).** In a `pr`-mode review, `fr-ui-detect.sh`
  reports whether the diff touches frontend UI and Step 4.6 prints one line — `UI preview — not shown:
  <reason>`. It does **not** launch the app or take screenshots. Launching a review tree is an
  arbitrary-code-execution risk that cannot be gated away: a tree under review may be untrusted (a
  `--pr` fetch, or a fork / dependabot branch checked out locally and reviewed with `--mode pr`), and
  whether the code is your own — its provenance — is not mechanically decidable from the branch, the
  scope, or git author metadata. Rather than ship a launch gated on a signal that cannot be trusted,
  the step reports UI presence only; to view the UI, open the branch yourself. Never blocks the verdict,
  never posts to the PR.
- **Run log `schema:7`** adds an optional `risk` pass and top-level `risk_level`, a `ui_preview`
  object (`frontend` + `reason`), and `narrative.diagram`, all pr-mode only and all distinguished from
  their absent forms in older entries.
- New script `fr-ui-detect.sh` with test coverage; SKILL.md otherwise carries the pass prompts.

## 0.14.0 — 2026-09-07

### `fresh-review` 0.7.0 → 0.8.0: pr-remote runs the gstack `/review` army

Fresh-review deliberately leaves gstack `/review`'s structural specialists (`performance`,
`data-migration`, `api-contract`, Red Team) to `/ship` Step 9 — the reasoning being that you run
`/ship` on the diff you land, so running `/review` here too double-bills the same army. That reasoning
is author-centric and breaks in **pr-remote** mode (reviewing someone else's PR by number or URL):
you are not the author and you never ship that branch, so no `/ship` of yours ever runs those
specialists on it. Without a fix they reviewed the PR *never*, not twice.

- **New Pass R — the review army, pr-remote only.** When `CHECKPOINT: pr_remote` and `HAS_GSTACK: 1`,
  Step 5 launches a fourth subagent that runs gstack `/review` **report-only** against the PR head in
  `SOURCE_ROOT`: its critical pass, Review Army specialists, quality score, and adversarial/Red Team
  pass, with Step 5 Fix-First and Step 5.8 persist overridden off so nothing is fixed, asked, or
  logged. Findings merge into triage tagged `review`.
- **Verdict is honest about coverage.** The pr-remote `not covered here` line now states the
  structural specialists were *covered here by Pass R* — or, when `HAS_GSTACK: 0`, that they are
  genuinely unowned because no ship of yours will run them either. The pass line gains a pr-remote
  `review ✓n | ✗` field.
- **Run log `schema:6`** adds an optional `review` pass, present only on pr-remote runs with gstack,
  disambiguated from the historical `schema:2` `gstack` pass.
- No script changes: `SOURCE_ROOT`, `HAS_GSTACK`, and the `pr_remote` mutation-check branch already
  existed. SKILL.md only.

## 0.13.0 — 2026-09-03

### New plugin: `worktree-cleanup` 0.1.0

Safely tidy git worktrees. One bash driver
(`plugins/worktree-cleanup/scripts/worktree-cleanup.sh`) classifies every linked worktree and, by
default, deletes nothing.

- **Dry run first.** With no `--remove`, it prints a `REMOVE` / `KEEP` / `PRUNABLE` verdict per
  worktree. A worktree is kept whenever it has uncommitted changes (modified *or* untracked files,
  seen even under `status.showUntrackedFiles=no`), commits not reachable from any remote-tracking
  branch, gitignored local files (a `.env`, a build cache), or a lock. "Unpublished" is measured as
  `git rev-list --count <HEAD> --not --remotes`, so a detached HEAD already merged to a remote under
  another name still reads as safe; a repo with no remote keeps everything.
- **Removal is opt-in and per-path.** `--remove PATH` (repeatable) deletes only the exact paths
  named, re-classifying each first (against the same canonical path git then acts on) and refusing
  any that are not safe. `--force` is the only way past a `KEEP` — it discards that named worktree
  and forwards the second force a lock needs — and never removes the primary worktree. `--prune`
  clears stale entries for directories already gone, and its failure surfaces in the exit code.
- **Hardened against data loss.** Inherited `GIT_*` routing is dropped so a status read can't be
  aimed at a different index than the delete; the check is measured against local remote-tracking
  refs, so `git fetch` first when that matters (the dry run says so). Ships a 41-assertion regression
  suite covering every verdict and refusal path.
- **`everything` 0.3.0 → 0.4.0** now depends on `worktree-cleanup`.

## 0.12.0 — 2026-08-26

### `fresh-review` 0.6.1 → 0.7.0: Codex is opt-in

The cross-model Codex pass (Pass C) used to run on every review whenever `codex` was on PATH. It now
runs **only when the invocation asks for it**. The default run is the two Claude critics (lattice +
`/cso`); Codex is added with a new `--codex` flag, resolved once from the request ("with codex",
"cross-model review", "codex pass").

- **`fr-preflight.sh`** gains a `--codex` flag (off by default) and writes/emits `CODEX_REQUESTED`.
  The flag is orthogonal to `--mode` and `--pr`. Risk class never conscripts Codex — it gates
  `/cso`'s depth only.
- **Pass C** launches in Step 5 only when `CODEX_REQUESTED: 1` and `HAS_CODEX: 1`. The Step 6 join,
  Step 8.5 addendum, pass line, and triage convergence all treat an un-requested Codex as absent —
  distinct from a requested one that failed.
- **Handoff to `/ship`.** A Codex-off run hands ship `lattice,cso`, so ship runs its own structured
  and adversarial Codex on the final diff. `fr-ship-gate.sh` already conditions its Codex cuts on
  `codex` being in the logged passes, so no gate change was needed. `references/ship-dispatch-gate.md`
  now states this explicitly.
- **Run log schema 5.** Adds `codex_requested`; the `codex` pass is omitted from `passes[]` when the
  run did not request it (a never-launched pass is distinct from a failed one). Readers of `schema:4`
  assume `codex_requested: true`, since Codex ran unconditionally then.

## 0.11.1 — 2026-08-26

### `fresh-review` 0.6.0 → 0.6.1: fix six correctness findings from PR review

Human review of the vendored v0.6.0 copy (consumed by another repo) surfaced six defects, all in
the skill and its `fr-*.sh` scripts. Fixed upstream so consumers re-vendor an already-patched copy.

- **Codex PR-mode base (SKILL.md).** The Pass C `codex review` command hard-coded `--base "$BASE"`.
  Under `REVIEW_SCOPE="pr"` a branch *name* resolves against local refs and silently diffs the PR
  head against your own `main`. The scope flag is now built from `REVIEW_SCOPE`: `--base "$DIFF_BASE"`
  (the merge-base SHA) for PR, `--commit "$CHECKPOINT_SHA"` for working, `--base "$BASE"` for branch.
- **Ship-gate cuts (`fr-ship-gate.sh`).** The `testing` / `maintainability` / Codex cuts fired
  whenever the matching pass had run, ignoring drift and the prior run's `status`. A cut removes a
  lens from ship's final gate, so it now fires only when the reviewed tree is byte-identical to HEAD
  (`tier2`) **and** the prior `status` was `clean`. `tier1` and `issues_found` cut nothing.
- **Restore under incomplete state (`fr-checkpoint.sh`, `fr-restore.sh`).** A run that died between
  `git add -A` and the CHECKPOINT record left the index staged with no way back, and `set -u` aborted
  the restore on the missing var. The checkpoint now persists a pessimistic marker *before* staging,
  and restore tolerates a missing CHECKPOINT by recovering the index from the recorded `INDEX_TREE` —
  but only for a local run (`PR_REF` empty), so an interrupted pr-remote run, where nothing of ours
  ever staged, is never clobbered by an unnecessary `read-tree`.
- **Silent restore failures (`fr-restore.sh`).** `git reset --soft` / `git read-tree` failures were
  ignored while the script still printed `RESET: done` / `INDEX: restored`. Each exit status is now
  checked, reported as `failed` in its field, and reflected in a non-zero exit code.
- **Leaked PR worktree (`fr-pr-resolve.sh`).** A `git worktree add` that registered the entry but
  failed at checkout left a directory `git worktree prune` could not reap, and its path was never
  persisted for restore. It is now force-removed (entry + directory) before returning `unresolved`.
- **Unescaped state values (`fr-preflight.sh`, `fr-pr-resolve.sh`).** `state.env` values were
  single-quoted without escaping, so a `'` in a repo path or branch name broke every later `source`.
  Every value in both writers now goes through the `kv` quote-escaping helper — including
  fr-pr-resolve.sh's bulk block (`SOURCE_ROOT`, `PR_WT`, `PR_BASE_NAME`), which the review flagged as
  the same latent class.
- **Tests.** `test-ship-gate.sh` updated for the drift/status conditioning; new `test-restore-recovery.sh`
  covers the incomplete-state and read-tree-failure paths; `test-review-mode.sh` pins the state.env
  quoting round-trip.

## 0.11.0 — 2026-08-26

### `vault-tools` 0.4.0 → 0.5.0: add the `vault-route` skill (clear the mobile inbox)

Shaked captures on his phone with the Obsidian Web Clipper, which can only write into `00 Inbox/`.
Web-clipped articles piled up there — mixed with the odd hand-typed note — with nothing to route
them into the reading pipeline. The RSS Dashboard and desktop Web Clipper already save straight into
`Reading/Inbox`; this gap was specifically the mobile path.

**New skill `vault-route`** (`/vault-tools:route`, natural-language "route the inbox"). Sweeps
`00 Inbox/`, classifies each note, normalises article clips into `Reading/Inbox` reading notes with
correct frontmatter (extracting source/author/published where the clip carries them, blank rather
than guessed), sends high-confidence known types (meetings → Meetings, recipes → Recipes) to their
PARA folder, and leaves anything ambiguous in place with a report line. Default mode is
propose-the-routing-table-then-move — nothing is relocated before Shaked confirms the batch. It
routes and normalises only; it never ingests, never sets a verdict, and never deletes. Shipped with a
`commands/route.md` desktop wrapper, matching the sibling skills.

**Schema first.** Routing moves files between folders, which the vault's `AGENTS.md` guardrail 7
forbade. Before building the skill, `AGENTS.md` was amended (with Shaked's sign-off) to add a fourth
operation, "Route", relax guardrail 7 to permit `00 Inbox/` → destination moves, and add those moves
to Permissions → Allowed. The raw-layer and never-delete guardrails were left untouched — routing
moves working-area captures only and never touches `Reading/Archive`, `Books/`, `Podcasts/`, or
`rss-dashboard-data/`. The human-facing `HOWTO — Working With the Vault.md` was updated to match.

## 0.10.0 — 2026-08-26

### `fresh-review` 0.5.0 → 0.6.0: generate a pinned, vendored copy for consumer repos

The Claude Desktop app cannot execute typed `/plugin:command` slash commands, so a team
cannot consume fresh-review as a plugin there — the desktop `/` menu lists a skill but returns
`Unknown command` when one is selected, and natural-language triggering is the only route.
The way a repo actually gets fresh-review in both terminal and desktop is a git-committed
**project skill** at `<repo>/.claude/skills/fresh-review/`. To keep a single maintained source
without hand-copying, this release adds a generator.

- **`scripts/vendor.sh <target-skill-dir>`** copies `SKILL.md` and every `fr-*.sh` (never
  itself, never non-`fr-*` scripts) into the target, rewriting all 13
  `${CLAUDE_PLUGIN_ROOT}/scripts/` references to
  `$(git rev-parse --show-toplevel)/.claude/skills/fresh-review/scripts/` so the vendored
  scripts resolve from any cwd inside the consumer repo with no plugin root. Prose mentions of
  `~/.claude/skills/...` (gstack/cso/ship) are left intact — consumers have gstack (full tier).
  It writes a `.fresh-review-version` pin/drift stamp (`<version>  <short sha>`) and is
  idempotent.
- **`tests/test-vendor.sh`** asserts zero surviving `${CLAUDE_PLUGIN_ROOT}` in the output, all
  `fr-*.sh` present and executable, `vendor.sh` absent from the output, and a stamped version
  matching `plugin.json`. Picked up automatically by `scripts/test.sh`.

### `upgrade-all` 0.4.0 → 0.5.0: offer to sync vendored consumers after a fresh-review bump

After the plugin updates, when the SUMMARY shows `fresh-review: UPGRADED`, the skill now offers
to re-vendor consumer repos. It resolves the freshly-installed `vendor.sh` from the version-keyed
cache (falling back to a marketplace checkout or local clone), pre-suggests repos that carry a
`.fresh-review-version` stamp, asks which path(s) to sync (generic — never hardcodes a target),
runs the generator, reports the stamp change and touched files, and offers a per-repo branch +
commit while leaving the PR to the user.

## 0.9.0 — 2026-08-25

### `fresh-review` 0.4.1 → 0.5.0: add a slash command so the desktop app can run the review

The `fresh-review` skill could not be run from the Claude Desktop app. Selecting
`/fresh-review:fresh-review` from the desktop `/` menu returned `Unknown command: /fresh-review:fresh-review`.
Root cause: the plugin shipped only a skill (`skills/fresh-review/SKILL.md`) and no command file. The
terminal CLI auto-bridges a skill into a `/plugin:skill` slash command, so it worked there; the desktop
app's slash executor only runs real command files, so it listed the skill for discoverability but had
nothing to execute. (Sibling plugins that work in desktop — e.g. sparkpilot — ship real `commands/*.md`.)

**Fix.** Added `commands/review.md` → `/fresh-review:review`, a thin wrapper whose prompt hands the user's
arguments verbatim to the fresh-review skill via the Skill tool. A distinct command name was required: when
a command and a skill share a name, the skill takes precedence, so a same-named command would be shadowed in
the CLI and never reach the desktop's command route. The skill still resolves its own mode (default
pre-commit review vs. `pr` mode) from the passed arguments — `SKILL.md` remains the single source of truth
and is unchanged. CLI invocation (`/fresh-review:fresh-review`, bare `/fresh-review`) is unaffected; desktop
users now select `/fresh-review:review`.

### Desktop command wrappers for the remaining skill-only plugins

An audit found every other skill-only plugin had the same desktop gap: selecting `/<plugin>:<skill>` from the
desktop `/` menu returned `Unknown command`, because none shipped a command file. Added a distinctly-named
thin command wrapper per skill (each delegates to its skill via the Skill tool, passing `$ARGUMENTS`
verbatim). A distinct name is required — a same-named command is shadowed by its skill. Natural-language
triggering already worked in desktop and is unchanged; these wrappers add the slash-menu route.

- **`pull-all` 0.1.0 → 0.2.0** — `commands/run.md` → `/pull-all:run`.
- **`upgrade-all` 0.3.0 → 0.4.0** — `commands/run.md` → `/upgrade-all:run`.
- **`restaurant-search` 0.1.0 → 0.2.0** — `commands/search.md` → `/restaurant-search:search`.
- **`vault-tools` 0.3.0 → 0.4.0** — one wrapper per skill: `/vault-tools:ingest`, `:query`, `:lint`,
  `:book-digest`, `:book-note`, `:podcast` (the skills keep their `vault-` prefixed names).

The `everything` meta-plugin ships no skills of its own, so it needs no wrapper.

## 0.8.1 — 2026-08-23

### `fresh-review` 0.4.0 → 0.4.1: fix cross-marketplace dependency so the skill loads

After a Claude Code upgrade the `fresh-review` skill stopped appearing in the skill listing.
Root cause: `plugin.json` declared its lattice dependency as the string `"lattice@lattice"`.
The `plugin@marketplace` string form is not a valid `dependencies` entry — cross-marketplace
dependencies must use the object form. The resolver could not satisfy the dependency, so Claude
Code disabled the whole plugin, taking its skill with it. Every sibling ShuratCode plugin kept
loading because none declares a cross-marketplace dependency.

**Fix.** Changed the dependency to `{ "name": "lattice", "marketplace": "lattice" }`. The
`allowCrossMarketplaceDependenciesOn: ["lattice"]` allow-list in `marketplace.json` was already
correct and is unchanged. Picked up after merge by re-syncing the marketplace.

## 0.8.0 — 2026-08-23

### `vault-tools` 0.2.0 → 0.3.0: podcast ingest — `vault-podcast`

The vault's `Podcasts/` pipeline (capture note, source ladder, `transcribe.sh`, Dashboard)
existed in `AGENTS.md` and on disk, but nothing drove it. `vault-podcast` is the sixth
`vault-tools` skill and the agent side of that pipeline, deferring to `AGENTS.md` as the
single source of truth and encoding only the podcast-specific workflow.

**`vault-podcast` — turn a podcast episode into wiki.** Everything about it follows from one
fact: the agent cannot hear audio, so the durable knowledge is in the ideas discussed, never
a file it can open. It creates the capture note in `Podcasts/Inbox` (the sanctioned raw-layer
exception) and climbs the source ladder — published transcript (rung 1), Shaked's takeaways
(rung 2), show notes (rung 3), nothing (rung 4) — announcing the rung it lands on. Its spine
is the hard stop: on rung 3 or 4 it reports what's missing and asks (transcribe with `medium`
for Hebrew / give takeaways / `verdict: skip`) rather than write zettels from a marketing
blurb — the same guardrail-1 failure as the book-digest empty-notes stop. From a rung-1/2
source it runs the standard Ingest: discuss-then-write, literature note plus verdict-gated
zettels fused into existing notes, index/log, ingest stamp, archive move, one commit, reindex.

Supports the Triage and Discuss trigger modes (Discuss — "I listened to X, here's what stuck"
— is first-class, since rung 2 is often all there is and often the better filter). Hebrew
episodes produce Hebrew notes; the two legacy `Podcast`-tagged zettels are flagged for lint,
not silently retagged, and stand as fusion targets for new management / LLM-security material.

No vault content was modified — repo-only. Verified by dry-running the reasoning on two real
episodes (Radical Candor S1E15, Lang Talks / Itamar Golan); both correctly hard-stop and
write nothing.

## 0.7.0 — 2026-08-23

### `vault-tools` 0.1.0 → 0.2.0: two book skills — `vault-book-digest` and `vault-book-note`

The vault's `AGENTS.md` grew a full **Book digest flow** (2026-08-23), mirroring the new
podcast pipeline: books are a raw source whose text never enters the vault, so the only
material a digest has is what Shaked wrote in a book note's `## Notes`. Two skills implement
that contract, both deferring to `AGENTS.md`.

**`vault-book-digest` — turn a read book's notes into wiki.** Triggers only on `status: read`
+ `verdict` set + `## Notes` with substance (the `Library.base` → Ingest Queue set); never
sweeps `Books/`. Its spine is the hard stop: a `verdict` on an empty `## Notes` means there is
nothing to digest, so it stops rather than manufacture a book report from a title and a rating
— the book-shaped version of the podcast rung-3 stop, and the same guardrail-1 failure. It
corrects Shaked's fast-written names and dates and fact-checks the digest, but never pads from
general knowledge of the book (yield is bounded by his notes, not the book's length); carries
his own observations over attributed to him; writes the digest to `20 Literature/` only,
leaving `Books/` the ingest stamp; and consolidates zettels hard — the exemplar book was cut
from 56 zettels to 6.

**`vault-book-note` — create or fix a book's metadata.** Give it a title and it web-searches
the bibliographic facts (author, language, year, cover) and writes a new book note, or fills/
corrects those fields on an existing one. Metadata only: it never touches `## Notes` /
`## Review` or Shaked's curation fields (`rating`, `verdict`, `status`, dates), and never the
digest stamp. Like the digest skill it treats any non-stamp write to `Books/` as a
Shaked-authorized carve-out pending an `AGENTS.md` amendment, and confirms before writing.

Design decisions taken with Shaked: digest only at `status: read` (a book he's still reading
waits, even with rich notes); re-digests update the literature note in place; the agent's hard
stop — not a new `Library.base` surface — is the guard for the empty-notes trap the Bases
filter can't see. Both skills still await their first run on a real book, which is the true
test of whether the spec survives contact with an actual note.

## 0.6.0 — 2026-08-23

### New plugin `vault-tools` 0.1.0: ingest, query, and lint for the second-brain vault

Three skills that operate an LLM-maintained Obsidian vault following the LLM-Wiki pattern:
`vault-ingest` turns a raw source into a literature note plus fused atomic zettels,
`vault-query` answers a question from the vault's own notes with citations, and `vault-lint`
produces a health-check report of duplicates, orphans, dead links, and stale content.

**Each skill defers to the vault's `AGENTS.md` rather than restating it.** Every skill opens
by loading `AGENTS.md` in full and treats it as the single source of truth — "if this
conflicts with AGENTS.md, AGENTS.md wins." The skills encode only the workflow steps and the
triggers; the folder map, naming, tags, language rules, and guardrails live in one place, so
the vault's contract can change without a plugin release chasing it.

**They are packaged as a plugin so plugin-update keeps them current.** The skills are
vault-specific but distributed the same way as the rest of the marketplace — installed and
updated through the plugin system, not hand-copied into `~/.claude/skills`, which drifts.

`everything` 0.2.0 → 0.3.0 now depends on `vault-tools`.

## 0.5.0 — 2026-08-05

### `fresh-review` 0.3.1 → 0.4.0: a PR review mode that explains the change in plain English

fresh-review had one mode and one product: a verdict and a list of findings. It answered *is this
correct* and never *what is this*. The new `pr` mode adds the second answer — a plain-English
account of what a change does, at the altitude of someone who owns the product and does not read
code, written in the repo's own domain vocabulary rather than in file paths and function names.

**It reviews *and* narrates.** The narrative is a fourth pass added to the existing three, not a
cheaper substitute for them. A summary that has not been reviewed is how a change gets waved
through on the strength of a good description.

**The narrator is isolated exactly as hard as the critics are.** Commit messages, PR titles, plans,
and design docs are all forbidden to it. That looks perverse for a summarizer — the intent is right
there — until you notice that a narrative built from the author's description is a restatement of
the claim rather than a check on it. Built from the code alone it is the one artifact that can
*disagree* with the PR title, and Step 8 prints that disagreement as a `⚠` line. The run log records
it as `narrative.title_mismatch`, which over many runs is the direct measure of whether the mode is
telling anyone anything.

**The vocabulary is resolved and labelled, never assumed.** `fr-ddd-vocab.sh` prefers the
ddd-refiner's `.lattice/standards/ddd-principles.md`, extracting its glossary, bounded-context, and
invariant sections into a brief; with no document it falls back to generic tactical terms and says
so as `VOCAB: atom-defaults`. A narrative in the repo's real ubiquitous language and one in textbook
DDD terms read almost identically and are worth very different amounts, so the reader is told which
one they got — the same reason `HAS_GSTACK: 0` is stated rather than quietly absorbed. The
orchestrator never loads the document itself; a full refiner output runs to a thousand lines.

**Pass N is told, at length, not to write like a diff.** No paths, no line numbers, no code, no
function names except where the name is itself a domain term. No "refactored", "updated", or
"various changes". And when a change has no domain meaning — CI, lockfiles, formatting — it must say
exactly that and leave the domain sections at `none`. Inventing a domain story for a build change is
the failure that would make every future narrative untrustworthy, so it is called out as such in the
prompt, in the failure modes, and in the examples.

**`--pr 42` reviews someone else's PR**, by number or URL. `fr-pr-resolve.sh` fetches
`pull/N/head` and builds a *detached worktree* at the PR head, because reviewers are told to open
source files when the patch alone cannot settle a question — and with only a patch those reads would
hit the user's checkout, a different commit, producing confident findings about a file nobody is
proposing to merge. `SOURCE_ROOT` now points every pass, and Codex's working directory, at the right
tree. A PR in a foreign repo is refused rather than half-reviewed: there is no tree here to build.

Four things change once you are not the author, and they change the reasoning rather than the
formatting: the verdict vocabulary becomes `APPROVE` / `APPROVE-WITH-COMMENTS` / `REQUEST-CHANGES`
(`COMMIT` on someone else's PR addresses the wrong person about the wrong tree); triage bucket 2
may no longer cite "a decision from this session", because there were none; bucket 4 requires that
you actually opened the file; and the `/ship` handoff is skipped, since logging another branch's
findings into your own gate would suppress them on a branch you never reviewed.

**No mode posts anything to GitHub.** Not a comment, not a review, not a PR body — including in
pr-remote mode where a PR is plainly sitting there. Publishing under the user's name is theirs to
decide, and this skill is designed to run unattended inside `/loop`.

### Two data-loss traps found and closed while making room for it

**`fr-restore.sh` gated its index restore on `CHECKPOINT != "skipped"`.** That was exactly
equivalent to `committed|failed` for as long as those were the only other states — and pr-remote
adds a fourth. Under it nothing is ever staged, so the old test would have `read-tree`'d a
pre-review index snapshot over the live one and silently discarded anything the user staged while
the review was running. It prints `INDEX: restored`, which looks precisely like success. The gate is
now on the two states by name, and `test-pr-mode.sh` asserts that a file staged mid-review is still
staged afterwards — confirmed to fail against the old logic.

**`fr-mutation-check.sh` would have called the user's own work a reviewer leak.** Its
`committed|skipped` branch treats *any* dirt as a reviewer's, which is sound only because those two
states leave a clean tree at fan-out. pr-remote leaves the user's uncommitted work untouched and
present, so it takes the baseline-diff branch instead. It also now checks the PR worktree separately
(`PR_WT_LEAK`) — dirt there needs no revert, since restore deletes the tree, but a reviewer that
ignored "do not fix" may equally have ignored the forbidden-reads list.

**`fr-preflight.sh` gained argument parsing**, and with it the rule that an unknown flag or mode
exits non-zero instead of falling back to a default: a silently-defaulted `--pr` would review the
local branch under someone else's PR number. Its two stop conditions are also skipped under `--pr`,
both being statements about the local tree — a clean checkout on `main` is the *normal* state to
review someone else's PR from, and `nothing_to_review` there would kill the run with a message that
reads exactly like a correct answer.

### Tests

**`plugins/fresh-review/tests/test-pr-mode.sh` — 44 assertions.** `gh` is stubbed; the fetch is
real, against a local origin carrying a real `refs/pull/42/head`, the same ref name GitHub serves.
Covers ref parsing, `foreign_repo`, `gh_missing`, that `SOURCE_ROOT` holds the PR head's file
contents while the user's checkout stays on the base commit, worktree placement and teardown,
temp-ref deletion, restore idempotence, both mutation-check branches, and all three vocabulary
resolutions.

**`plugins/fresh-review/tests/test-review-mode.sh` — 20 assertions**, new coverage for the default
path, which had none. Four of the scripts it runs were edited here, so it pins the round trip a
review depends on: checkpoint → packet → mutation check → restore, ending with a staged file still
staged and an unstaged modification still unstaged.

## 0.4.2 — 2026-08-02

### Repo tooling: CI, a release gate, and the first plugin test suite

0.4.1 shipped two fixes that had been merged and silently undelivered. Nothing in the repo
could have caught either one — there was no CI at all, and `scripts/validate.sh` checks manifest
*shape*, not release *delivery*. Both gaps are now closed.

**`scripts/check-release.sh` — the release gate.** Diffs the working tree against the merge-base
with the target branch and fails when a plugin's files changed without an increase to
`plugins/<name>/.claude-plugin/plugin.json`'s `version`. Replayed against history, it blocks PR #8
and PR #9 — the two merges that shipped nothing — and passes PR #10, the bump that finally
delivered them. It also enforces the two adjacent conventions (marketplace version bump,
CHANGELOG entry) and rejects a `version` key duplicated into a marketplace entry, which can only
ever drift because Claude Code always reads plugin.json's value.

Two deliberate exemptions, both there to keep the gate credible rather than ignored:

- **Test-only changes need no bump.** `tests/` ships in the cache but cannot change installed
  behavior, and forcing a release for a test edit is the fastest way to train everyone to click
  past the failure. Matches how changesets and semantic-release treat them.
- **The gate is PR-only.** On a push to `main` the merge-base is `HEAD`, so it would compare
  nothing against nothing and pass vacuously.

**`plugins/fresh-review/tests/test-ship-gate.sh` — 26 assertions on `fr-ship-gate.sh`.** Every
assertion is on the resolved *tier*, never on "the script exited 0", because the bug it exists to
catch produced a perfectly well-formed `FR_GATE: none` — the same answer the gate legitimately
gives when there is no recent run. Confirmed to fail 13 of 26 against the pre-fix script and pass
26 of 26 after. Fixtures are built with `json.dumps`, the same serializer `fr-handoff.sh` uses, so
they track the writer instead of restating a guess about it.

**`scripts/test.sh`** runs every `plugins/*/tests/test-*.sh`. **`.github/workflows/ci.yml`** runs
validate, tests, and the release gate on every PR — with `fetch-depth: 0`, without which the
merge-base does not exist in a shallow clone and the gate cannot resolve a base.

**`scripts/validate.sh`** now also runs `claude plugin validate --strict` over the marketplace and
every plugin, skipped where the CLI is absent. It catches schema drift this repo does not model,
but note what it did *not* catch: all six manifests passed `--strict` throughout the entire period
both fixes were undelivered.

## 0.4.1 — 2026-08-02

### `fresh-review` 0.3.0 → 0.3.1

**The ship dispatch gate never matched its own review-log entry, so the whole optimization was
silently discarded.** `fr-handoff.sh` builds the handoff payload with `json.dumps`, whose default
separator emits `"skill": "fresh-review"` — with a space. `fr-ship-gate.sh` grepped the raw reader
output for the compact spelling `"skill":"fresh-review"`. It never matched, so every invocation
fell through to `no_fresh_review_entry` → `FR_GATE: none` with all four `CUT_*` flags at `no`.

The failure mode is the expensive kind: `none` is also the correct answer when there genuinely is
no recent run, so a gate that *always* returns `none` looks exactly like a gate that is working
and simply has nothing to trim. `/ship` paid for the full Step 9 specialist army on every run
that a fresh-review had already covered. The gate has been inert since it was introduced in 0.3.0.

Fixed by selecting the entry from *parsed* JSON — read each line, compare the `skill` field —
instead of text-matching one particular serialization. Writer spacing can no longer break it.
Reported by a session that reproduced the script's logic with a whitespace-tolerant match and got
the true tier (`tier1`) the gate should have returned.

Two notes for anyone editing that block:

- The selector is fed via `python3 -c "$SELECT_LAST"`, **not** `python3 - <<PY`. The heredoc form
  claims stdin, so the piped entries never arrive and the gate returns `none` again — which is
  what the first attempt at this fix did, caught only because the fixtures assert on the tier
  rather than on "the script ran".
- `entry_unparseable` is now `entry_has_no_timestamp`; a corrupt line is skipped during selection
  and falls through to `no_fresh_review_entry`. Both still resolve to `FR_GATE: none`, which
  remains the only safe default — a missed trim costs duplicated work, a wrong trim drops a lens.

Verified against fake `gstack-review-read` fixtures: spaced JSON (the real writer format) resolves
`tier1` on a drifted tree and `tier2` on a clean identical tree including `CUT_CODEX_ADVERSARIAL`,
`passes: lattice` alone leaves both Codex cuts at `no`, a dead checkpoint commit gives
`checkpoint_commit_gone`, and the five failure paths each degrade to `none` with a distinct
reason. Before the fix, all three success cases returned `none`.

**This release also finally delivers 0.4.0's `.lattice/context/**` fix, which had never reached a
single machine.** `claude plugins update` refreshes the marketplace clone but extracts into a
cache keyed on the `version` in `plugins/<name>/.claude-plugin/plugin.json`. PR #8 changed
`SKILL.md` without bumping that version, so `update` compared 0.3.0 to 0.3.0, reported `CURRENT`,
and left the stale cache in place — the forbidden-reads list running on disk still omitted
`.lattice/context/**`. Both fixes ship together here because the bump is what makes either of
them real.

The rule this implies: **a content-only change to a plugin is not shipped until its `version` is
bumped.** `CURRENT` in an upgrade summary means "the cached version string matches", not "you are
running the merged code".

## 0.4.0 — 2026-07-29

### New plugin: `pull-all` 0.1.0

`/pull-all <path>` walks a directory tree, finds every git repo under it, and brings each
one's main branch up to date with origin — in parallel, with one summary block instead of
per-repo git noise. `plugins/everything` 0.1.0 → 0.2.0 to pick it up.

The work is in `scripts/pull-all.sh`; the skill is its man page. Semantics that fell out of
testing against a fixture tree covering clean / dirty / detached / diverged / `master`-default
/ no-remote / submodule / no-local-main repos:

- **Never switches branches.** A repo checked out on `feature/x` gets its main advanced via
  `git fetch origin main:main`, which moves the ref without touching the worktree. Verified:
  the branch stays `feature/x` and the working file stays at its pre-update content while
  `main` lands exactly on `origin/main`.
- **Never merges non-fast-forward.** `merge --ff-only` for the checked-out case, a plain ref
  fetch otherwise. Ahead-*and*-behind is reported `DIVERGED` and left alone.
- **Never touches a dirty tree** (tracked modifications ⇒ `SKIPPED`; untracked files are
  ignored, since they don't block a fast-forward).
- **`git pull` is never invoked**, so a configured `pull.rebase` can't change behavior.
- Statuses sort worst-first — `FAILED`, `DIVERGED`, `SKIPPED`, then `UPDATED` / `CREATED` /
  `CURRENT` — so the lines needing a human are at the top of what the agent reads.

Two defaults exist because the first real scan of `~` got them wrong:

- **Dot-directories are pruned.** Without that, a `~` scan finds `~/.nvm` and `~/.oh-my-zsh`
  and offers to update them. `~/.nvm` sits at a detached HEAD, so it would have grown a local
  `master` branch it never had. `--hidden` opts back in.
- **A missing target branch is `SKIPPED`, not created.** Creating branches in a repo that
  deliberately has none is the surprising choice; the fetch already refreshed `origin/main`,
  so there is nothing lost. `--create` opts in.

The find expression is `\( -name '.[^.]*' ! -name .git \) -prune -o -name .git -print`. The
`! -name .git` is load-bearing — `.git` is itself a dot-name, so pruning dot-dirs without the
exclusion prunes every repo before `-print` sees it and the script silently reports zero repos.

Written for bash 3.2 (macOS `/bin/bash`): no associative arrays, no `wait -n`, no `mapfile`.
The `-j` throttle polls `jobs -rp`, and the per-repo network timeout is a hand-rolled
background-and-poll helper rather than `timeout(1)`, which macOS doesn't ship. `GIT_TERMINAL_PROMPT=0`
plus `ssh -o BatchMode=yes` mean an auth-requiring remote fails fast instead of hanging on a prompt.

#### Bare repos with linked worktrees

Running against a real 18-repo work tree found two bugs the synthetic fixtures missed, both
triggered by one repo: `core.bare = true`, files still on disk, real checkouts living in
linked worktrees (the Cursor / `.claude/worktrees` pattern).

- **A bare repo still answers `symbolic-ref HEAD` with a branch name**, so the target looked
  checked out and the run took the `merge --ff-only` path, dying with `fatal: this operation
  must be run in a work tree`. Bare is now detected with `git rev-parse --is-bare-repository`
  and routed to the ref-fetch path, which is what a bare repo wants anyway.
- **`git status` exits 128 in a bare repo, and the dirty gate read it as clean.** Only stdout
  was captured, so an errored status was indistinguishable from no modifications — the repo
  passed the safety check and then failed at the merge. A crash was the *lucky* outcome here;
  the same fail-open would have mattered more in a repo where the merge could have succeeded.
  The check now tests the exit status and reports `cannot read status`.

**Only the primary worktree is ever written to.** Nothing under `<repo>/.claude/worktrees/*`
or `~/.cursor/worktrees/*` is touched — those are in-flight task checkouts belonging to an
open session, not repos to freshen. Two layers enforce it: discovery reports a `.git` *file*
as `SKIPPED  submodule or linked worktree`, and a repo whose target branch turns out to be
checked out in a linked worktree is `SKIPPED  <branch> is checked out in linked worktree
<path>`. git also refuses to fetch into a branch checked out anywhere, so there is no safe
action in that case regardless.

Note that `git worktree list` includes the *primary* worktree, so on an ordinary repo sitting
on main the reported holder is the repo directory itself. The lookup runs only after the
`cur == target` case has returned, so normal repos never reach it and are never mistaken for
a linked holder.

Both shapes are now permanent fixtures. Verified on the work tree: 9 repos fast-forwarded to
land exactly on `origin/*`, a repo on `docs/add-agents-md` kept its branch and worktree, the
bare repo's three Cursor worktrees were untouched, and 3 dirty repos stayed dirty and
un-advanced.

## 0.3.1 — 2026-07-27

### `fresh-review` 0.2.0 → 0.2.1

**The reviewer-mutation guard was dead on clean-tree runs, and it failed silently.** Step 3 is
skipped wholesale when `DIRTY=0`, which left `CHECKPOINT` and `CHECKPOINT_SHA` unset. An unset
`CHECKPOINT` is not `committed`, so Step 6.5 took its no-checkpoint branch and diffed against a
`pre-fanout.status` that was never written. `diff` sends that error to *stderr* and `|| true`
swallows the exit code, so `LEAK` captured empty stdout and the check reported **no leak**
regardless of what a reviewer wrote to the tree. A crash would have been the better failure —
this looked like a passing safety check.

The dead path is `DIRTY=0` + `AHEAD>0`, which Step 1 itself calls "the normal shape of an open
PR whose work is fully committed and pushed" — so the guard was inert on one of the skill's most
common invocations. Reported by Copilot on `vi-activate` PR #262 (filed as low-confidence; it was
correct).

Fixed by treating the skipped case like the clean-tree case, which is the stronger of the two
available checks: when `DIRTY=0` the tree genuinely was clean at fan-out, so *any* dirt is a
leak, where a baseline snapshot would only have caught deltas. Step 3 now sets
`CHECKPOINT=skipped` explicitly, Step 6.5 matches `committed|skipped` with `case` and documents
that neither `skipped` nor an unset value may fall through, and Step 9's index restore is gated
on `!= skipped` so the code matches its own stated rule rather than relying on `read-tree`
happening to be a no-op there.

**Same root cause, second symptom: `/ship` suppression silently never applied on
fully-committed branches.** `CHECKPOINT_SHA` was also unset on the skip path, so Step 4 wrote an
empty `CHECKPOINT=` into `scope.txt` and Step 8.6 logged `"commit":""` to the handoff — matching
nothing, disabling the dedup that Step 8.6 exists to provide. Now set from `git rev-parse HEAD`.

Verified all three checkpoint states plus unset: the mutation check fires in every one, and Step
9's two undos gate correctly per state.

## 0.3.0 — 2026-07-27

### `upgrade-all` 0.2.0 → 0.3.0

**`/upgrade-all` never updated this marketplace's own plugins.** It refreshed marketplace
metadata with `claude plugins marketplace update`, then updated a hardcoded list of
`lattice`, `aws-core`, and `sparkpilot` — so `fresh-review` and its siblings stayed pinned at
whatever version was installed, indefinitely and silently. Found while checking why the local
install was still on `fresh-review` 0.1.0 after the 0.2.0 release.

The list now also covers `everything`, `fresh-review`, `restaurant-search`, and `upgrade-all`.
`upgrade-all` updates itself last: a new version installs into a sibling
`cache/<marketplace>/<plugin>/<version>/` directory rather than overwriting the running
script, so it is safe either way, but ordering it last removes the question entirely.

The `claude CLI not found` fallback branch was looping-ified so the skip list cannot drift out
of sync with the update list again — the previous form repeated each plugin name by hand and
would have needed a second edit that is easy to forget.

Verified against the real CLI that the `CURRENT` classifier still fires correctly: an
up-to-date plugin prints `✔ fresh-review is already at the latest version (0.2.0).`, which
matches the existing `already|up to date|up-to-date|no update` pattern. Without that check a
current plugin would have been mislabelled `UPGRADED` in every summary.

Skill description and body updated to name the plugins actually covered.

## 0.2.0 — 2026-07-27

### `fresh-review` 0.1.0 → 0.2.0

Driven by four problems observed across real runs in `vi-activate`, `lakehouse-kit`, and
`vi-ds-models`.

**The chat output buried the verdict.** The report file was written for the agents and the
user got a pointer to it. Added an **Output contract** and a new Step 8 with a fixed shape:
verdict on the first line, then every finding from every pass, deduplicated and tagged with
which passes raised it, bucketed into blockers / by-design / noise / misread. Disk is now
explicitly the archive, and "full report at `<path>`" is called out as not an acceptable
substitute for the findings.

**Every pass re-derived the same diff, and all their prose came home.** Added a **Token
discipline** section with four invariants, and a shared diff packet (`packet/diff.patch`,
`files.txt`, `stat.txt`, `scope.txt`) built once and handed to all four reviewers by path.
The orchestrator no longer reads the diff at all — Step 4 classifies risk with `grep -c` and
consumes only the counts. The biggest saving is the new compact return contract: each pass
writes its narrative to `raw/<pass>.md` and returns a fixed block of one-line findings.
Previously `/review`'s full output — dashboards, specialist merges, synthesis blocks — landed
in the orchestrator context verbatim.

**There were no logs.** `grep -rl fresh-review ~/.gstack/projects/` matched exactly one file,
and nothing from the three repos above; `$RAW_DIR` was a `mktemp -d`, so every raw report was
already gone. Runs now persist to `$REPORT_DIR/runs/<run_id>/` with the packet, raw reports,
`report.md`, and `run.json`, indexed in `runs.jsonl` (schema 2) and mirrored to the gstack
timeline. Per-pass durations, per-pass finding counts, triage bucket counts, and the previously
unrecorded exit code of the `/ship` handoff are all captured. The schema is deliberately
generic so a future cross-skill run-analysis tool can read it without a per-skill parser.

**Codex was the critical path.** It ran as two serial 5-minute passes *inside* Pass B's
`/review`, behind everything else that skill does. Hoisted out into Pass D, launched in the
same message as the three subagents so it overlaps them.

### Ported upstream from the vi-activate fork

The `vi-activate` copy at `.claude/skills/fresh-review/` had diverged with fixes the marketplace
version lacked. Three were live bugs here:

- **`AHEAD` was computed from `@{upstream}..HEAD`.** A fully pushed PR branch reports `AHEAD=0`, so
  with a clean tree the skill stopped with "nothing to review" while a complete reviewable diff sat
  in front of it. Now `$DIFF_BASE..HEAD`, with `@{upstream}` kept only as the fallback for when
  there is no `origin/$BASE` to merge-base against.
- **The index restore flattened partially staged files.** `STAGED_BEFORE` recorded path *names*, so
  restoring re-staged whole files and silently folded unstaged hunks into the index, destroying the
  split the user built. Replaced with `INDEX_TREE=$(git write-tree)` and `git read-tree`, which
  restores staged content exactly.
- **A failed checkpoint commit left everything staged.** `git add -A` runs before the commit, so
  treating a commit failure as "no checkpoint, skip the restore" never undid the `add`. The two
  undos are now independent: `git read-tree` runs whenever `git add -A` ran, `git reset --soft
  HEAD~1` only when the commit actually landed.

Also adopted: the unmerged-index guard (`INDEX_TREE=none` stops at preflight rather than
checkpointing a conflicted tree); **Step 6.5, a mechanical reviewer-mutation check** that
quarantines and reverts post-fan-out dirt, since subagents inherit the parent's tool access and
"do not fix anything" was unenforced prose; a **Pass A stop before lattice's "Step 5: Harvest
Learnings"**, which writes to the tracked `.lattice/learnings/operational-learnings.md` and blocks
on a confirmation question; a **Pass C stop after `/cso` Phase 12**, taking the findings report
without remediation; `SPAWNED_SESSION: true` as the non-interactive lever with an explicit warning
never to set `GSTACK_HEADLESS` (`gstack-session-kind` maps `headless` to `BLOCKED — stop and wait`);
the rationale for per-pass stop lists at all (the subagent reads the nested skill as executable
instructions and the last instruction wins); "Pass B is the expected offender" audit guidance; and
`.lattice/learnings/**` in allowed reads.

### Fixed

- **Run logs fragmented across worktrees.** `$REPORT_DIR` falls back to `$(git rev-parse --git-dir)`,
  which in a worktree resolves to `.git/worktrees/<name>` — so the index scattered per-worktree and
  was deleted with them, leaving cross-run analysis seeing a fraction of the history. Run directories
  still live at `$REPORT_DIR`, but `runs.jsonl` now goes to `$LOG_DIR`, pinned to
  `git rev-parse --git-common-dir` and shared by every worktree of a repo.
- **Pass B was the least isolated of the three passes.** `/review` Step 1.5 (Scope Drift
  Detection) plus Plan File Discovery and Fallback Intent Sources deliberately read plan files,
  `TODOS.md`, and the PR body via `gh pr view` in order to establish "stated intent" — exactly
  what the isolation contract forbids. Step 6's `FILES_READ:` audit could never have caught the
  `gh pr view` call, since it is not a file read. Pass B now names those steps and skips them,
  along with the Fix-First pipeline (which edits code, contradicting "do not fix anything"),
  Greptile, TODOS cross-reference, and docs staleness. The specialist dispatch and adversarial
  subagent — the reason the pass exists — are kept.
- **Pass B fanned out to nine nested subagents, most of them duplicates.** Unconstrained it
  dispatches seven `specialists/*.md`, plus Red Team (a separate conditional dispatch after Step
  4.6, triggered at `DIFF_LINES > 200` or any specialist CRITICAL), plus the always-on Step 5.7
  Claude adversarial subagent. `testing` and `maintainability` are marked always-on above 50
  changed lines and duplicate Pass A's lattice `test-quality` and `clean-code` atoms, directly
  contradicting Pass B's own instruction to skip clean-code findings. Pass B now dispatches
  exactly five: `security`, `performance`, `data-migration`, `api-contract`, and **Red Team** —
  kept because it is second-order, receiving the merged specialist findings and hunting what they
  missed on cross-cutting and integration boundaries, which is anti-correlated with every other
  pass by construction. `testing`, `maintainability`, and `design` are suppressed, and the Step 5.7
  Claude adversarial subagent reverts to its documented fallback role, running only when Codex is
  unavailable rather than as a third correlated adversarial lens. Red Team is force-activated on
  high-risk diffs, since suppressing three specialists lowers the odds of its CRITICAL trigger
  firing. All five are pointed at the shared packet rather than each running `git merge-base` and
  `git diff`, as their stock prompts instruct.
- Noted in the skill that `gstack-specialist-stats` reports `0 reviews analyzed`, so Step 4.5's
  `[GATE_CANDIDATE]` adaptive gating has never had data and scope gating is the only filter that
  actually operates — the specialist roster cannot be left to prune itself.
- **Convergence was treated as uniformly strong evidence.** Two Claude passes running similar
  checklists agreeing is one reviewer counted twice, not corroboration. The triage override now
  weights convergence by source independence — Codex-plus-Claude strongest, `cso`-plus-
  `gstack/security` moderate, `lattice`-plus-`gstack` on craft findings weak. Pass B tags each
  finding with the specialist that raised it so triage can tell these apart.
- **Codex used `codex exec`; switched to `codex review`.** `review` scopes natively via `--base`
  and emits structured severity-marked findings; `exec` returns prose needing a parse. Verified
  against codex-cli 0.145.0: `--base` and a custom `[PROMPT]` are mutually exclusive, so the
  isolation contract cannot be injected — acceptable, because a separate process running a
  different model family with no conversation history is already the strongest isolation here.
- **Codex no longer runs under a hard kill.** gstack sets the Bash tool's `timeout: 300000`,
  which burns the full budget and discards the work. It now runs backgrounded, making the budget
  a join deadline: late results land via a Step 8.5 addendum recording whether they moved the
  verdict, rather than being thrown away.
- Added `-c approval_policy="never" -c sandbox_mode="read-only"` so a background run cannot stall
  on an approval prompt (the user's `~/.codex/config.toml` sets `approval_mode = "approve"`), and
  so read-only is enforced by the process rather than by instruction. Dropped
  `--enable web_search_cached`, which adds latency and rarely pays on a diff review.
- Step numbering was non-monotonic in the workflow — the packet build was numbered before the
  checkpoint it must run after. Renumbered so the documented order matches the required order.
- Guarded the retention `rm -rf` on a non-empty `$REPORT_DIR` and an existing `runs/`.

Measured for context: `codex review --base` takes **29.6s on a completely empty diff** — process
start, one git probe, one model round trip. That floor is why it must never gate the verdict.

## 0.1.0 — 2026-07-27

Initial marketplace. Three authored skills, extracted from `~/.claude/skills/` and the
Claude Desktop skill store.

### Added

- `fresh-review` 0.1.0 — pre-commit review with producer/reviewer context separation.
- `upgrade-all` 0.2.0 — one-shot Homebrew / gstack / Claude-plugin maintenance.
- `restaurant-search` 0.1.0 — three-gate restaurant finder (area → open → verified menu).
- `everything` 0.1.0 — dependency-only meta-plugin installing all three.
- `chat-skills/restaurant-search` — claude.ai Chat variant.
- `scripts/validate.sh`, `scripts/build-chat-skills.sh`.

### Fixed during extraction

These were live defects in the skills as they sat in `~/.claude/skills/`:

- **`upgrade-all` would have broken on install.** It invoked
  `~/.claude/skills/upgrade-all/upgrade-all.sh`, but an installed plugin lives under
  `~/.claude/plugins/cache/…`, where that path does not exist. Now
  `${CLAUDE_PLUGIN_ROOT}/scripts/upgrade-all.sh`.
- **`upgrade-all` used a `triggers:` frontmatter key**, which Claude Code does not support
  and silently ignores — so those four trigger phrases were never matching anything. Folded
  into `description`, which is what routing actually reads.
- **`fresh-review` listed `Task` in `allowed-tools`.** No such tool exists; the entry was
  inert. Removed — `Agent` was already present and is the real one.
- **`fresh-review` hardcoded `~/.claude/skills/gstack/bin`** in its Step 7.5 handoff while
  its own preflight computed the same path into `$GSTACK_BIN`. The preflight now probes both
  known gstack locations (`~/.claude/skills/gstack`, `~/.gstack/repos/gstack`) and Step 7.5
  uses the resolved variable.

### Known limitations

- gstack cannot be a plugin dependency — it is a git clone, not a plugin. `fresh-review`
  detects it at preflight and degrades to a single-lens verdict when it is absent.
- Homebrew and the `claude` CLI likewise cannot be auto-provisioned; `upgrade-all` reports
  them `SKIPPED`.
- Claude Code has no install-time or post-install hook, so there is no sanctioned place to
  run provisioning at install. `SessionStart` is the only automatic entry point.
