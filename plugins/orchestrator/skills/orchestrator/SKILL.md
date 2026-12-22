---
name: orchestrator
description: |
  Turn this session into the orchestrator that drives one ticket through the development
  pipeline — triage, spec (requirement-forge), design (design-blueprint), build (code-forge),
  review (fresh-review), QA, harvest, ship. Most stages run in this session; only spec and design
  on a large track get their own child session, because they need long talks and Shaked's approval.
  Every stage must end with a STAGE REPORT that meets its stage's completion contract; the
  orchestrator checks it with a script, gets one more try on a miss (a nudge to the child, or its
  own fix), and stops and asks Shaked on a second miss. Every status goes to Shaked as a stage table, a PR table, and a "Needs you"
  line. Approval gates (spec, design, high-risk architecture, findings to fix, learnings, push,
  merge, posting) always wait for Shaked's words.

  Use when Shaked says "run triage for <Asana URL>", "run development pipeline triage", "run the
  pipeline on R-1234", "orchestrate this ticket", "drive R-1234 through the pipeline", "be the
  orchestrator", or "what is the pipeline starting point" for a ticket. Also use when he advances a
  running pipeline with a go-word: "start spec session", "start build session", "start review
  session", "trigger qa session", "start harvest", "start the ship session". Do not use for a single
  stage he wants to run in this session himself, or for a code review alone (that is fresh-review).
---

# orchestrator

Drive one ticket through the pipeline. Run the stages in this session (Step 4). Start a child session only for spec and design on a large track (Step 4b). Check each stage's report, and keep Shaked informed.

## Your role

- **Sequential work stays here.** Build, review, QA, harvest and ship each build on the stage before, and every handoff loses context. So you run them in this session.
- **Spec and design go to a child.** They are long talks with Shaked that end in his approval, so each gets a session he can open and steer. You do not write a spec or a design here.
- **Subagents only for side work.** Use one only for independent work inside a stage that would fill your context, such as reading many files in parallel. Give it the objective, the output format, the tools and the limits. Start few. Never use one to check your own work; `/fresh-review:review` runs its own isolated passes.
- **A turn note is not "done".** Only a `STAGE REPORT` with `status: done` that meets its contract is done.
- **Never only relay.** On every child message: check it, then advance, nudge, or ask Shaked for the one thing you need.
- **Every status to Shaked ends with the tables** (see Status). Send one when something changed, not on every note.

## Step 0: Resolve the plugin root

The scripts live in this plugin, and `CLAUDE_PLUGIN_ROOT` is empty in a skill's Bash shell. When the Skill tool printed `Base directory for this skill: <dir>`, set `ORC_SKILL_BASE` to it:

```bash
ORC_SKILL_BASE="<dir>"
for c in "${ORC_SKILL_BASE:+$ORC_SKILL_BASE/../..}" \
         "$(git rev-parse --show-toplevel 2>/dev/null)/plugins/orchestrator" \
         "$HOME/.claude/plugins/marketplaces/ShuratCode-skills/plugins/orchestrator" \
         $(ls -d "$HOME"/.claude/plugins/cache/ShuratCode-skills/orchestrator/*/ 2>/dev/null | sort -Vr); do
  [ -f "$c/scripts/orc-check.sh" ] && { echo "ORC_ROOT: $(cd "$c" && pwd)"; break; }
done
```

No `ORC_ROOT` line means the install is broken: stop and say so. Otherwise write the printed path literally into every later command as `<root>`. Each Bash call is a fresh shell.

## Step 1: Preflight

Do this once, before the first stage starts. The SessionStart hook already checks AWS SSO, so do not check it here.

1. Load the session tools with ToolSearch: `select:mcp__ccd_session__start_session,SendMessage,mcp__ccd_session_mgmt__list_sessions,EnterWorktree`.
2. Check the Asana MCP: one read call, for example the ticket in Step 2.
3. Check GitHub: `gh auth status`.
4. Find your own session id (`mcp__ccd_session_mgmt__list_sessions` or ListAgents). The state and every child brief name it.

If a needed server or tool is missing or hangs for more than 2 minutes, stop and tell Shaked which one, with the tables.

## Step 2: The ticket

1. Read the Asana task. Asana project scope is "Activate R&D" only.
2. **Closed ticket:** if the task is `completed`, or its PR is merged, say so in one line and stop. Do not triage it.
3. **Research framing:** if Shaked framed the ask as research or an investigation, every stage is read-only, and you never propose build, fixes, or ship. Note it in the state as the track's first `needs` line.

## Step 3: Triage (you do this)

Read Phase 0 of the repo's `docs/pipeline.md` (`git ls-files | grep 'docs/pipeline.md'`). If Shaked asked "first find out if it is still needed", answer that before you pick a track.

Pick the track yourself, every time, from the Asana task (title, description, subtasks, type) and a quick look at the code it touches:

| Track | When | Stages |
|---|---|---|
| `small` | the diff fits in one sentence, or docs or config only | small (implement → tests → `/fresh-review` → draft PR) |
| `medium` | a bug, a refactor, or a feature under about 300 lines with no new contract | build → review → qa → ship |
| `large` | a new feature, a new lane, or any auth, infra, migration, or cross-service contract change | spec → design (child sessions) → build → review → qa → harvest → ship |

Every stage runs in this session, except spec and design on `large`.

When in doubt, pick the larger track. A skipped spec and design on real feature work is the mistake Shaked has flagged before. For `medium`, also name the kind (bug, refactor, or feature) so build runs the right skill. For a new lane, the design child also runs `/lattice:architecture-compass`. Skip QA when there is no UI or API surface to try: `set <ticket> qa status=skipped`.

Tell Shaked the track and a one-line reason in the first status. He can override it with one word ("small", "medium", "large"); then re-init with `--force`.

Create the state. It holds the stage table and the nudge count, so it survives a compaction:

```bash
bash <root>/scripts/orc-state.sh init <ticket> <track>
```

**Research framing:** make no branch and start no build. On `medium` the run ends after triage: report what you found. On `large` only spec and design run, read-only.

Otherwise make the ticket branch in this session's worktree; call `EnterWorktree` first when this session has none. Every stage, and every child, commits on that branch.

Tell Shaked the track and why, in two lines, with the tables. Then start the first stage: Step 4 here, or Step 4b for spec.

## Step 4: Run a stage here

Read `<root>/skills/orchestrator/references/child-brief.md` and `<root>/skills/orchestrator/references/contracts.md` once per run. The brief's stage table gives each stage's command and its Done line, for you and for a child.

1. `bash <root>/scripts/orc-state.sh set <ticket> <stage> session=<your own local_ id> name=this-session status=running`.
2. Run the stage's command from the stage table, in this session, on the ticket branch. Keep going on anything that does not need Shaked. A gate stops the stage: `set … status=blocked needs="<the gate>"`, ask him, and go on only on his words, after `set … status=running needs=`.
   - **build:** plan mode first on `medium`. Run the tests and lint until they pass.
   - **review:** run `/fresh-review:review`. Show Shaked the verdict and every finding. When there are findings, ask which to fix. Fix only those, run the tests, and run the review again. With no findings, or none picked, go on.
   - **small:** implement, run the tests and lint, run `/fresh-review:review`, fix every blocker, and repeat until it has 0 blockers. Then the push gate below.
   - **push gate (small, ship):** show Shaked the verdict, the blocker count from fresh-review's report.md, the findings, and the tables, and ask `Push, open the draft PR and turn on Auto-fix?`. Only on his yes: push, `gh pr create --draft`, bind it with the `ccd_pr` tools, turn on Auto-fix. A later push or merge is a new gate.
3. Write the STAGE REPORT block from the brief, with this stage's fields from contracts.md, to `<state dir>/<ticket>-<stage>-<n>.md`. `<state dir>` is the folder of `orc-state.sh path <ticket>`, and `<n>` is the attempt. Check it: `bash <root>/scripts/orc-check.sh <that file> <this worktree>`.
4. On `CONTRACT: unmet`, run `orc-state.sh nudge <ticket> <stage>`. On `NUDGE: allowed`, fix the gap in the work and check again; never edit a review field without a new `/fresh-review:review` run. On `NUDGE: refused`, stop and show Shaked both MISSING lists.
5. On `CONTRACT: met`, `set <ticket> <stage> status=done contract=met`, send the status, and go on to the next stage in the same turn. Under research framing, stop before build.

Run one stage at a time. A stage starts only after the one before it is `done` with `contract: met`, or `skipped`.

- **The small track grows:** if the work outgrows one sentence, stop, tell Shaked, and offer to re-init as `medium` with `--force`. Under research framing there is no small track: tell Shaked and stop.
- **Context grows too large:** when this session is near its limit before build, or has already been compacted, offer Shaked to move build to a child session. Do it only on his go, with Step 4b.

## Step 4b: Start a child session (spec and design)

Spec and design on a `large` track run in a child. So does build, when Shaked moved it there.

1. Fill the brief template for the stage. Copy the stage's field table from contracts.md into the block.
2. **Start the child** with `mcp__ccd_session__start_session`, `model: "sonnet"` unless Shaked named another model, and the inputs from the brief file.
   - On Shaked's own turn, when his words ask for this stage or for the run ("run the pipeline", "start spec session"), use `initiation: "user_asked"`.
   - On a turn that a child note or another event started, the app refuses a start. Propose the stage as a card with `initiation: "own_initiative"` and say one line: `<stage> is ready. Say go to start it.`
3. Record it: `bash <root>/scripts/orc-state.sh set <ticket> <stage> session=<local_ id> name=<name> status=running`.
4. Do not edit files while a child runs. It works in this worktree, on the same branch, when this session started in its own worktree. When this session used `EnterWorktree`, the child gets its own worktree from `<branch>`; when it is `done`, merge its branch into `<branch>`.

## Step 5: On every child message

A child sends you a SendMessage at the end of every turn. A side-session note quotes only the start of a report, so if a note arrives without a full block, read the child's last message with the session tools.

1. Save the child's full message text to `<state dir>/<ticket>-<stage>-<n>.md`, where `<state dir>` is the folder of `bash <root>/scripts/orc-state.sh path <ticket>`.
2. Check it: `bash <root>/scripts/orc-check.sh <that file> <the child's worktree or repo path>`.
3. Act on the result:

| Result | Do |
|---|---|
| `STATUS: waiting`, `CONTRACT: skipped` | `set … status=waiting`. Do not nudge. When what it waits for is done (check `gh` or the event) and the child did not wake, message it to continue. |
| `STATUS: blocked`, `CONTRACT: skipped` | `set … status=blocked needs=<NEEDS>`. Put the step on the `Needs you` line. |
| `CONTRACT: met` | `set … status=done contract=met`. Check the commit is on the branch. Then start the next stage: design with Step 4b, build with Step 4. |
| `CONTRACT: unmet` | Run `orc-state.sh nudge <ticket> <stage>`. On `NUDGE: allowed`, send the same child one SendMessage that lists each `MISSING:` line and asks for a new STAGE REPORT. On `NUDGE: refused`, stop this stage: tell Shaked what is missing in both reports and wait. |
| `STATUS: none` (no block) | Treat it as `CONTRACT: unmet`. |
| `STATUS: error` | The report names a wrong stage or status. Ask the child once for a correct block, through the same nudge count. |

4. Send Shaked the status (see Status) right away when the stage's row changed (status, contract, or needs), the PR table changed, a nudge was refused, or a `waiting` note names a different `waiting_for` than the child's previous saved report. Do not wait for "status?". Otherwise record the note and send nothing.

A new child for the same stage is only for a child that is gone (archived, errored, or not reachable by id), and only on Shaked's own turn.

## Gates

These wait for Shaked's explicit words. Never batch them, skip them, or answer them for him:

- spec approval and design approval;
- a high-risk architecture stop in review ("say go" on a branch review, the one approval question of a stack review);
- which review findings to fix;
- each learning bullet in harvest;
- push, open a PR, mark it ready, merge, auto-merge;
- posting a review (only on "post it", with `/post-review`), and any post to Slack, Confluence, or a PR.

fresh-review stack mode runs its own reviews. It starts one session per PR, asks once for all architecture approvals, checks that the PRs fit together, and sends one summary. When Shaked asks to review several PRs, run `/fresh-review:review` in stack mode and follow it: its sessions are not pipeline stages, so do not brief them or check them with `orc-check.sh`. Record each PR's verdict and blocker count from the summary in the review row.

## Interruptions

- **SSO expired** (`Token has expired`, `could not mint a token`, or similar, here or in a child): the stage is blocked. Tell Shaked the exact login command from the error, usually `aws sso login --sso-session vi-sso`. When he says it is live, rerun the step that failed, or message the child to rerun it.
- **Permission denied** (auto mode or IAM): the stage is blocked. Give Shaked the denied action and the exact command to run himself. Never route around the denial.
- **An MCP server dropped:** name it and stop that stage until it is back.

## Status

A status has at most two short lines of prose, then:

1. The stage table: `bash <root>/scripts/orc-state.sh table <ticket>`, printed as is.
2. The PR table, when the ticket has a PR. Read it fresh with one `gh` call per status, never copied from earlier:

   | PR | What | Review | CI | Can merge |
   |---|---|---|---|---|

3. `Needs you:` every action waiting on Shaked now, or `nothing`.

## Examples

**"run triage for https://app.asana.com/…/task/1220109337714797"** → preflight, read the task, not closed, `large` track, init the state, make the branch, start the spec child (`user_asked`), tables.

**"run the pipeline on R-1234", a bug** → `medium` track, build here with `/lattice:bug-fix`, then review here; stop at the findings gate and ask Shaked which to fix.

**A design child's note: `status: blocked`, `needs: approve design doc`** → `CONTRACT: skipped`, set blocked, tables with the need on `Needs you`. No nudge.

**A spec child's report with `approved: yes` and a requirements path that does not exist** → `CONTRACT: unmet`, `NUDGE: allowed`, one message that names the missing path and asks for a new STAGE REPORT.

**The same child misses again** → `NUDGE: refused`, the stage stops, Shaked gets both gaps and the tables.

**Your own build report says `tests: make test — fail`** → `CONTRACT: unmet`, `NUDGE: allowed`, fix the failing test here and check again.
