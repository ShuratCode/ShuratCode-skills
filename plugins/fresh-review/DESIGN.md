# fresh-review — design notes

For maintainers. The skill never reads this file during a run. Each section gives the reasons for a rule that `skills/fresh-review/SKILL.md` or a file in `skills/fresh-review/references/` states in short.

## Why this skill exists

When you design, write, and review code in the same session, the reviewer-Claude already agrees with the design and knows the rationale. It rationalizes away its own decisions. Real review needs a reviewer that *lacks* the producer's context. This skill spawns subagents with strict context limits, optionally adds an out-of-process cross-model reviewer, and then triages their findings back in the producer context, where "by design" can be properly justified.

The same separation matters even more for *describing* a change. A summary written by someone who knows the intent restates the intent. A brief built from the code alone can contradict it. So Pass U, which sets the risk tier and draws the before and after, is isolated like the critics.

## Why a risk tier, and why only high stops

The user is an architect. They judge parts and how the parts connect, not lines of code, and Claude reads the code better than they do. So the human's time goes where the architecture moves, and nowhere else:

- **Low** (no architecture change) needs nothing from the human. The code review runs on its own, and the chat shows one line and the verdict.
- **Medium** (a change inside one bounded context, or an additive one across contexts) is worth seeing but rarely worth stopping for. The brief prints and the code review runs in the same turn. The architect reads it and can still stop the run.
- **High** (a mistake breaks someone outside the change, or is costly to undo) is where an architecture mistake costs the most, and where reviewing code the architect wants rebuilt wastes the run. So the run stops for a go. A rejected design ends the run with no code review.

An earlier version (0.13–0.20) explained every change and quizzed the user with open questions before any review. It cost a round trip on every run, including the many runs with no architecture change, and it tested whether the user had read the explanation rather than whether the design was right. The tier replaces it.

The tier is separate from the mechanical `RISK`. `RISK` counts risky patterns and sets the code review's depth (a wider Pass B security read, a required Codex); the tier is about architecture and sets what the human sees. A one-line change to an auth check has no architecture change and a deep review. A high tier also requires Codex: a boundary change is where a second model family pays.

## How the architecture tier is calibrated

The first rubric called every change that crossed a boundary `high`, and told Pass U to pick the higher tier when unsure. It marked 45% of first reviews `high` (335 PRs and branches). Most of the saved reasons were additive: an optional field, a read grant, one more caller of a trusted mechanism, a right removed. The run stopped for a go, and the log has no rejected design. So `high` now needs a named victim or a cost to undo, not only a crossed boundary.

Two rules keep real decisions `high`. A design that ships switched off is judged as if it were on, because the review is the time to object. An added field that a reader must obey, such as a filter, counts as a breaking change, because a reader that ignores it does the wrong thing with no error.

On 20 saved diffs the old rubric gave 12 `high` and the new one 3. Of 26 diffs that were `high` in the log, 6 stay `high`, and so do two migrations that rewrite stored data. The must-obey field rule was rated on 6 of these diffs only, and the cap for staging and tooling changes was added after the last rating. The sample is small, leaves out diffs over 2,500 lines, and one model pass can rate the same diff differently on another day. No new bounded context was in it. When you change the rubric, rate saved diffs with both versions, and include some that must stay `high`.

## Why the diagrams use domain words only

A diagram with class names is a code diagram, and the architect does not read code. Bounded contexts, aggregates, services, events, stores, and outside systems are the level at which the architect decides. The same node ids in both diagrams let the eye find what moved. When the repo has no DDD document (`VOCAB: atom-defaults`), the context names are inferred from the code, and the brief says so.

## Why chat has no code

The findings are for the session that fixes them, and that session reads `report.md`. The architect needs to know what goes wrong, for whom, and when — one plain sentence each. The diffs stay one link away.

## Why the final message repeats what the change does

The brief used to be printed in the middle of the run, and Step 8 was told not to print it again. In a desktop session the text between tool calls folds away, so the user saw a verdict and findings with no word on what the PR does. A scan of 100 low and medium reports from October to December 2026 found 4 that explained the change. A low tier never asked Pass U for an explanation at all.

So Pass U writes Before, Now, and Cost for every tier, and the last message of the turn carries them. Steps 9 and 10 run first, because a later message about the restored tree took the report's place as the last one.

## Why stack mode starts the sessions itself

Until 0.24.0 stack mode printed handoffs and the user pasted them by hand. In practice the user typed the coordinator's instructions each time: start a session per PR, collect the briefs, merge the comments. Those runs worked, so the skill now does the same.

- **One PR, one session.** Small PRs are no longer grouped. A finding always maps to one PR, which is what the user posts on. `--since-pr` still reviews a range when the user asks for it.
- **The reviews stay blind.** The handoff has no titles, no Slack text, and no findings from other PRs. The coordinator knows those, so it never triages code by itself.
- **A relayed go is checked against the coordinator's id.** Any local session can send a message that quotes the user. The handoff names the one session whose relay counts; from any other, the approval stays open.
- **The fit check is its own pass.** A contract that differs between two PRs is invisible to a review of either one. The pass reads the diffs alone, for the same reason Pass U does.

## Why the verdict words change on someone else's PR

The verdict vocabulary is not cosmetic. `COMMIT` on someone else's PR reads as an instruction to the wrong person about the wrong tree, and this skill's output is designed to be read verdict-first.

## Plugin root candidates (Step 0)

Candidates are ordered most-authoritative first: an ambient value wins; then the Skill tool's own base directory (two levels up from `skills/fresh-review`); then this repo's own checkout (the dev / worktree case, so local edits are what runs); then the marketplace clone; then the highest-versioned entry in the version-keyed cache. The first directory that actually holds `scripts/fr-preflight.sh` wins, so a stale or partial candidate is skipped rather than trusted.

## Preflight (Step 1)

**Neither of the last two can fire under `--pr`,** and that is deliberate: both describe the *local* tree, which is not the subject of a pr-remote review. A clean checkout on `main` is the normal state to review someone else's PR from, and `nothing_to_review` there would stop the run with a message that reads exactly like a correct answer. A conflicted index is likewise harmless in that mode — it is never staged, committed, or restored.

`AHEAD` counts commits **not in the base branch** (`$DIFF_BASE..HEAD`) — deliberately not `@{upstream}..HEAD`. Comparing a branch against its own upstream asks the wrong question: a fully pushed PR branch reports `AHEAD=0` even though its PR diff is a hundred commits wide, and a branch with no upstream falls back to `0`. Either would stop the skill with "nothing to review" while a complete, reviewable diff sits in front of it. The `@{upstream}` form survives only as the degraded fallback for when there is no `origin/$BASE` to merge-base against.

The run directory persists, unlike a `mktemp` scratch dir — it is the record that makes a run analyzable afterward. It lives under `.fresh-review/` when that path is already gitignored, and under the git dir otherwise. The script never appends to `.gitignore`: mutating a tracked file mid-review would inject a change into the diff under review.

`LOG_DIR` is deliberately the **common** git dir, not the per-worktree one. In a worktree `git rev-parse --git-dir` resolves to `.git/worktrees/<name>`, so an index written there would fragment across worktrees and be deleted with them — and cross-run analysis would silently see only a fraction of the history. Run directories stay local and disposable; the index in `LOG_DIR` is the durable record. Entries may therefore outlive the run directory they point at, which is expected.

## Why the skill never runs the app (Step 4.6)

Earlier drafts launched the app to screenshot the changed routes. That was removed in v0.9.0 because launching a review tree is an arbitrary-code-execution risk on the reviewer's host, and the risk cannot be gated away:

- A tree under review may hold untrusted code — a PR fetched with `--pr` (pr-remote), **or** a fork / dependabot branch checked out locally and reviewed with `--mode pr`.
- Launching it (`preview_start` on a committed `.claude/launch.json`, or a `dev`/`storybook` script) runs the author's code with the reviewer's live `gh` / cloud / DB credentials.
- **Provenance — "is this tree my own code?" — is not mechanically decidable.** A locally-checked-out untrusted branch is `REVIEW_SCOPE=branch` with `SOURCE_ROOT` pointing at your own checkout, indistinguishable from your own feature branch. Gating on scope or filesystem location (the earlier fix attempt) leaves the local-checkout door open, and git author metadata is spoofable. There is no signal here worth trusting with code execution.

So the skill does not launch, in any mode. Do not reintroduce a launch path gated on scope, worktree disposability, or author metadata — none of those is a trust boundary.

From 0.21.0 the brief shows the screenshots the PR description already carries (`fr-ui-images.sh`). That needs no code to run. The script fetches only from GitHub's attachment hosts, sends the `gh` token only there (curl drops it on the redirect to the storage host), caps the count and the size, and keeps a file only when its magic bytes say it is an image. A link to any other host is counted and left alone: fetching it would tell that host the user opened the PR.

## Why each pass carries an explicit stop list (Step 5)

This command is a full interactive workflow that ends in *acting*, not merely reporting: `/lattice:review` ends by writing to a tracked file. A generic "be non-interactive and read-only" in the isolation contract does not reliably beat a nested skill's own numbered steps — the subagent is reading that skill as executable instructions, and the last instruction it reads wins. So each pass below names the specific sub-steps to skip, *by their heading*, and Step 6.5 verifies the outcome mechanically rather than trusting the prompt. Both are needed: the prompt sets intent, the check catches the miss.

`SPAWNED_SESSION: true` is the mode we want for non-interactive runs: a skill that honors it auto-chooses the recommended option instead of calling AskUserQuestion.

## Codex invocation choices (Pass C)

Four things about this invocation are deliberate:

- **`codex review`, not `codex exec`.** `review` scopes natively and emits structured, severity-marked findings that drop into the triage table. `exec` returns prose that would have to be parsed.
- **Scope built from `REVIEW_SCOPE`, and therefore no custom prompt.** The CLI rejects `[PROMPT]` together with `--base` (`error: the argument '[PROMPT]' cannot be used with '--base <BRANCH>'`), so the isolation contract cannot be injected. `--base` still wins: a separate process running a different model family with no conversation history is the strongest isolation of any pass here, and handing it the base avoids spending agentic turns rediscovering the diff. The `case` above picks the scope flag per mode, and getting it wrong silently reviews the wrong commit range: `branch` diffs against the base branch (`--base "$BASE"`); `working` has no branch to diff and uses `--commit "$CHECKPOINT_SHA"`; `pr` must use `--base "$DIFF_BASE"` (the merge-base SHA, not `$BASE`) because a branch *name* there resolves against local refs and would silently diff the PR head against your own `main`.
- **`cd "$SOURCE_ROOT"`.** In review mode this is the repo root and the `cd` is a no-op. In pr-remote it is the only thing pointing Codex at the PR's commit instead of your checkout.
- **`approval_policy="never"` and `sandbox_mode="read-only"`.** A non-interactive background run that stalls on an approval prompt is indistinguishable from a slow one. Read-only also enforces "do not fix anything" at the process level rather than by instruction.
- **No `--enable web_search_cached`.** For a diff review it rarely pays and it adds latency.

Budget expectations: measured floor is ~30s on an *empty* diff (process start, git probe, one model round trip). Real diffs run minutes. That floor is why Codex must never gate the verdict.

## Index restore (Step 9)

The index restore is gated on those two states **by name**, not on `≠ skipped`, and the difference only shows up in pr-remote mode: nothing was ever staged there, so a `read-tree` would restore an index snapshot the user never asked for and silently discard anything they staged while the review was running. That is a data-losing no-op with no output to notice it by — `INDEX: restored` looks exactly like success.

## What the run log is for (Step 10)

**What this log is for.** Three questions it is designed to answer across runs:

- *Where does the time actually go?* Per-pass `duration_s` replaces the impression that "the run is slow" with the name of the pass that is slow.
- *Is Codex earning its place?* Now that Codex is opt-in, the question is two-sided: `codex_requested` across runs shows how often anyone reaches for it, and `codex.duration_s` against `codex.changed_verdict` over the runs that did request it is the evidence for whether it pays off when they do.
- *Which pass produces noise?* A pass whose findings land overwhelmingly in buckets 3 and 4 is miscalibrated for this repo and should be re-scoped or dropped.
- *Is the brief worth its stop?* `architecture.tier` across runs shows how often a change moves the architecture; a repo where nearly every change is `high` has a Pass U that has stopped discriminating. `architecture.gate: rejected` counts the designs the architect stopped before the code review. The `architecture` pass's `title_mismatch` says whether PR titles in this repo can be trusted.
- *Did the blocker bar stop the loops?* `triage.real_bug` per run, and how many re-reviews a PR needs, against the schema-12 runs (about seven blockers per run).

## Run-log schema history

**Plugin 0.26.0** adds the optional `data_changes` flag and the optional `data-model` pass. The schema number stays 14. A missing `data_changes` means that the pass did not exist, not that it was lost.

**Plugin 0.25.0** adds the optional keys `data_change`, `data_engines`, and `data_checklist`, and the optional `data-performance` pass (Pass P). The schema number stays 14. A reader treats missing keys as "no data code was detected".

**Plugin 0.23.0** drops the optional keys for the removed review pass, the handoff result, and the old tool flag, and no longer writes the `review` pass. The schema number stays 14. A reader treats missing keys as absent, and a missing `review` pass is never a lost lens.

**Schema history.** `schema:14` (plugin 0.21.0) replaces the understanding gate with the risk tier: `architecture` now holds `tier` (`low`/`medium`/`high`/`unknown`), `gate` (`auto`, `shown`, `approved`, `carried`, `pending`, `rejected`, `failed`), `parts`, `diagram` (`before,after` or `none`), and `ui_images`; `decisions`, `questions`, and `rounds` are gone. The `understanding` pass is renamed `architecture`. The `risk` pass (Pass K) and the top-level `risk_level` are gone — the tier takes their place — and `ui_preview` becomes `ui` (`frontend`, `images`, `links_skipped`). `codex_reason` adds `tier` and drops `risk-pass`. Reading a `schema:13` entry, treat `architecture.gate` `approved`/`carried`/`skipped` as an approval and `risk_level` as an approximation of the tier. Within `schema:13`, from plugin 0.19.0, `architecture.diagram` is a comma-separated list of the diagrams shown (`class`, `sequence`, `flow`) — Pass U now also draws a flow diagram; read an earlier `both` as `class,sequence`. From plugin 0.16.0, `architecture.diagram` can be `both` — Pass U now draws a class and a sequence diagram; earlier `schema:13` entries hold one kind at most. `schema:13` replaces the architecture gate with the understanding gate (the `architecture` object keeps its name and adds `questions` and `rounds`; new gate values `waived` and `trivial`; `rejected` and `not_needed` are gone), drops the `narrative` and `eng-review` passes (their jobs moved to the `understanding` pass), adds the `implementation` pass, makes `lattice` conditional on the new top-level `lattice_context`, and adds `comments` and `triage.should_fix` (bucket 5). Reading a `schema:12` entry, treat `lattice_context` as true — the pass always ran then — and `should_fix` as 0. `schema:12` adds `plugin_version` (the version of the plugin copy that ran, which can lag the installed one in a desktop session), `delta.source` (`record` or `runs_index`: where the last review was found), the `carried` architecture gate, and three delta reasons, `prior_blockers_unknown` and — after the user chose the whole PR — `no_prior_review` and `prior_reduced_coverage` as a chosen full review. Reading a `schema:11` entry, treat `plugin_version` and `delta.source` as absent-unknown (the source was always the record), and read its `full` reasons as automatic. `schema:11` adds re-review: an optional `delta` object (present only when `--delta` was asked for) and an optional `fix-check` pass (Pass F). On a `schema:11` entry with `delta.applied:true`, `diff`, `triage`, and the findings cover only the changes since `delta.prior_head`. Reading a `schema:10` entry, treat `delta` as absent — every review covered the whole PR. `schema:10` adds stack mode: an orchestrator entry with `mode: "stack"`, `verdict: "HANDOFF"`, no passes, and a `stack` object holding the plan; and an optional `stack` object on each unit's review entry linking it back by `id`. Reading a `schema:9` entry, treat `stack` as absent — stack mode did not exist. `schema:9` adds `codex_reason` (why Codex ran: the user asked, or high risk forced it — a `schema:8` `codex_requested:true` always means the user asked) and an `architecture` object (the gate's outcome, decision count, and whether a diagram was shown) and two optional passes, `architecture` (Pass D) and `eng-review` (Pass E). A run whose gate did not clear has neither the critic passes nor a normal verdict. Reading a `schema:8` entry, treat `architecture` as absent-unknown — the gate did not exist, and the implementation passes always ran. `schema:8` adds a `pr_context` object (whether the PR's description/discussion was gathered for triage, and its counts) and, for repos whose PR gate runs a static-analysis tool, a `static_analysis` object plus an optional `static-analysis` pass (Pass W) — present in any mode when the PR carried analyzer findings, absent otherwise. Reading a `schema:7` entry, treat `pr_context`, `static_analysis`, and the `static-analysis` pass as absent-unknown — none existed, and chat then carried the full narrative sections and coverage notes that `schema:8` moves to `report.md`. `schema:7` adds an optional `risk` pass (pr mode only), a top-level `risk_level` (Pass K's `low`/`med`/`high`, distinct from the always-present mechanical `risk`), a `ui_preview` object (pr mode only), and a `narrative.diagram` field. Reading a `schema:6` entry, treat `risk_level`, `ui_preview`, the `risk` pass, and `narrative.diagram` as absent-unknown — none existed, and the narrative then carried prose sections rather than a diagram. `schema:6` adds an optional `review` pass, which no current version writes; a reader must not treat its absence as a failure. Reading a `schema:5` entry, treat the `review` pass as absent-unknown. `schema:5` adds `codex_requested` and makes the `codex` pass optional — absent when the run did not request Codex. Reading a `schema:4` entry, treat `codex_requested` as absent-unknown but assume `true`, since Codex ran unconditionally then and its pass will be present. `schema:4` adds `mode`, an optional `pr` object, and an optional fourth `narrative` pass. `schema:3` has three passes and no mode field — read its absence as `review`, since pr mode did not exist. `schema:2` entries carry a different fourth pass from an older design; a tool reading across versions must not treat either fourth pass's absence as a failure. The shape is otherwise deliberately generic — `skill`, `run_id`, `duration_s`, `passes[]`, `verdict` — so a future cross-skill run-analysis tool can read it alongside other skills' logs without a per-skill parser.

## How the mechanical risk is calibrated

The first `RISK` rule matched bare words (`token`, `schema`, `session`) in the whole patch, with tests, docs, and context lines, and called any diff over 300 lines large. It marked 84% of first reviews `high` (577 PRs and branches), so it did not sort anything. `fr-risk.py` counts only changed lines in shipped files, matches precise terms, and sets the size limit at 500. On 138 saved diffs the share of `high` went from 83% to 49%. CI workflows, Terraform, and agent instruction files count even when their path looks like a test or a doc, because they run.

The cost is known. On the 117 saved diffs with a log line, Codex changed the verdict on 18, and 8 of those are now `normal`: they get Codex only on request or on a high tier. `RISK` never predicted where Codex pays off, so do not tune it on that number. Measure the share of `high` before you change the rule again.

## Why data changes get their own pass and their own section (Pass D)

A code review finds a broken migration. It does not answer what an architect asks about a schema: what is new, is a fact stored twice, is it clean, and did this need a table. Those answers matter when nothing is broken, so they are not findings, and a report that prints only findings loses them.

- **The pass must read the existing schema.** A duplicate is invisible in the diff, because the other copy is in a table that the diff does not touch. The isolation contract tells a reviewer to stay in the diff; Pass D is told the opposite, and a "no duplicate" answer with no existing schema in `FILES_READ` prints as `Not checked`.
- **The questions come from how teams review schemas.** Common database checklists ask for each fact in one place, a meaning for NULL, fitting types, and real keys. They keep one-to-one data in the same table, and give optional, sparse, or one-to-many data its own. Teams that deploy without downtime add first, move the data, and remove later, because the old code runs against the new schema during each deploy.
- **A script or the architecture pass starts it.** Most changes have no schema in them. `fr-schema-detect.sh` prefers a false match to a miss: a false match costs one pass that returns `CHANGES: 0`, and a miss hides a new table. When it cannot read the diff it says `unknown`, and the pass runs. A list of patterns never knows every ORM, so Pass U, which reads the whole diff on every run, is the second trigger. Either one can start Pass D, and neither can cancel it.
- **Iceberg tables get their own questions.** Keys are declared and not enforced, and there are no indexes, so the database checklist gives findings that nobody can act on. What goes wrong instead is rows stored twice, small files from a bad partition, a type change that is not allowed, and a write that changes the schema. The allowed type changes and the partition rule come from the Iceberg spec. An append or a read through `format("iceberg")` does not start the pass: it changes rows, not the schema.
- **It draws the schema before and after.** A migration shows steps, not the result, and teams that review schemas compare the two states. The reviewer that read the schema draws both, because a parser would need to know every ORM. The cost is that a drawing can be wrong, so every column must come from a file the pass opened, and a proposed fix is never drawn.
- **It never connects to a database.** The skill reads code only. A column that exists in production and not in the repo is out of its reach.

## Why Pass P reads sparkpilot's checklist but does not run sparkpilot

Pass I has one line on performance, and it is about web code: a query in a loop, an unbounded read. Spark cost comes from other places, such as shuffles, scans, and repeated actions, so data code gets its own reviewer.

- **It starts by itself.** The person who asks for the review often does not know that the diff needs it. The detector reads the imports of the changed files, not only the changed lines, because a changed join seldom comes with its import. On 38 saved diffs from 15 repos it chose 5, and all 5 were data code.
- **It takes the checklist, not the skill.** sparkpilot's `spark-debugging` skill starts from a job run: it calls AWS, reads Spark History, and writes a report. An isolated reviewer has none of that. Its "Spark code review" section is made for a review with no run, so the script copies that section into the packet at review time. The copy is never stale, and nothing from sparkpilot is stored in this repo.
- **The checklist is optional.** The script finds the section by its heading. When sparkpilot is absent, or renames the section, the pass uses its own seven checks.
- **It does not guess sizes.** Table size, partition spec, and query plan decide most Spark costs, and the code often shows none of them. Such a question becomes a `MEASURE` line under "Check before merge", not a finding.

## Why Pass B is a plain prompt

Pass B is a direct reading task, like Pass I: no nested skill, no steps to skip, no confidence gate. A plain "audit this code for security problems" request named more real advisories than a nested security skill did. Pass B keeps one bar: every finding names a concrete harm and an exploit path. Old run logs that name the pass `cso` count as `security` in `fr-delta.sh`.
