# orchestrator — design notes

For maintainers. The skill never reads this file during a run. Each section gives the reasons for a rule that `skills/orchestrator/SKILL.md` or `skills/orchestrator/references/contracts.md` states in short.

## Why this skill exists

Shaked runs one ticket through the development pipeline by keeping a parent session open and starting one child session per stage. Until now the parent's behavior lived only in chat prompts and in memory notes. The insights report (2026-07-22 to 2026-11-16) and the orchestrator transcripts show the same failures again and again:

- A child ends a turn while it still waits for a test run, a review pass, or CI, and the parent reads the turn note as "done".
- A child returns a short verdict with no findings, or a design that is still `draft`.
- The parent only relays a note and does not advance. Shaked asks "status?" or "Why you are not orchestrating?".
- Expired AWS SSO and permission denials stop a child, and nobody tells Shaked the exact fix.

This skill makes the parent's job explicit: run or start each stage, check each stage's final report against a written contract, try once more, and stop and ask when the contract still fails.

## Sources

The stage list is not invented. It comes from:

- `~/activate/vi-hub/activate/docs/pipeline.md`, the team's single source of truth for the phases.
- About 15 orchestrator sessions in `~/.claude/projects/-Users-shaked-eyal-activate-vi-hub--claude-worktrees-*` (for example `dev-pipeline-triage-37c8df` session `eedb1794`, `dev-pipeline-starting-point-d0997a` session `4c189582`, `review-pr-5926-1faf1e` session `3ca07f74`), with 172 `start_session` calls in total.
- The memory notes in `~/.claude/projects/-Users-shaked-eyal-activate-vi-hub/memory/` named `orchestrator-*` and `handoffs-*`.

The handoff pointed at `~/.claude/projects/-Users-shaked-eyal-activate/`. That folder has no pipeline runs; its matches were skill listings.

## The stages

| # | Stage | Who runs it | Command |
|---|---|---|---|
| 0 | TRIAGE | the parent | — (reads the ticket and `pipeline.md`) |
| 2 | SPEC | child | `/lattice:requirement-forge` |
| 3 | DESIGN | child | `/lattice:design-blueprint`, then the plan reviews the surface needs |
| 4 | BUILD | the parent | `/lattice:code-forge` (bug: `/lattice:bug-fix`, refactor: `/lattice:refactor-safely`) |
| 5 | REVIEW | the parent | `/fresh-review:review` (`--codex` for auth, IaC, migration, cross-account) |
| 6 | QA | the parent | Browser pane check with seed data |
| 7 | HARVEST | the parent | harvest learnings and prune the requirements index |
| 8 | SHIP | the parent | `gh pr create --draft` + Auto-fix |

Phase 1 (SHAPE) is optional and rare, so the skill starts it only when Shaked asks. Phase 9 (post-ship: `/monitor-pr`, `/canary`) is out of scope: ship turns on Auto-fix, and the app wakes the session.

Triage picks a track from the Asana ticket on every run: `small` (implement → tests → review → draft PR), `medium` (build → review → qa → ship) or `large` (all stages). Only SPEC and DESIGN on `large` start a child. Shaked can override it with one word. QA is skipped when there is no UI or API surface. `orc-state.sh` stamps `started` and `done` on each stage, and `orc-state.sh metrics <ticket>` prints the time per stage.

## Why triage stays in the parent

Triage is a routing decision, not a work product. In every transcript the parent did it. It needs the ticket, `pipeline.md`, and the closed check, and nothing else. A child for it would cost a session and a round trip to pick one word.

## Why most stages run in the parent

Before 0.4.0 every stage after triage ran in its own child session. Anthropic's guidance on sessions and subagents points the other way for most of them:

- Work that runs in sequence, where each step builds on the one before, belongs in one context. Anthropic's article on multi-agent systems says not to split "sequential phases of the same work", because each handoff loses context ([building multi-agent systems](https://claude.com/resources/articles/building-multi-agent-systems-when-and-how-to-use-them)). Build → review → QA → ship is that kind of work: review fixes need the build's reasoning, and ship needs the review's result.
- Multi-agent setups cost several times the tokens of one agent and do badly when the agents depend on each other ([multi-agent research system](https://www.anthropic.com/engineering/multi-agent-research-system)).
- The Opus 5 prompting guide says not to delegate work the model can finish itself, to keep spawn counts low, and not to use subagents to double-check its own work ([prompting Claude Opus 5](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5)).
- A separate session fits work that a person steers or approves on their own, and that you check back on later ([agents in Claude Code](https://code.claude.com/docs/en/agents), [parallel sessions and subagents](https://academy.claude.com/courses/ai-native-sdlc-playbook/parallel-sessions-and-subagents)). SPEC and DESIGN are that: long talks with Shaked that end in his approval. So they keep their own child.
- A subagent fits bounded, noisy side work whose summary is all the parent needs, such as reading many files ([subagents](https://code.claude.com/docs/en/subagents), [how and when to use subagents](https://claude.com/blog/how-and-when-to-use-subagents-in-claude-code)). The skill allows them only for that, and `/fresh-review` keeps its own isolated passes, which are the explicit checkpoint the article calls useful.

The cost is context. A large run can fill the parent's window before build. So the parent offers Shaked to move build to a child when it is near the limit or has been compacted, and does it only on his go.

The parent also runs the same contract on its own stages: it writes the STAGE REPORT to the state folder and checks it with `orc-check.sh`. The check stays mechanical whoever did the work.

## Why a completion contract

A child's turn note is not proof of done. The app says so itself: "A note on a session's turn does not mean its task is done." The contract turns "done" into a short list of facts the parent can check. Each stage ends with a `STAGE REPORT` block in a fixed shape, from a child or from the parent itself. The shape is what makes the check mechanical.

The block has a `status` line: `done`, `waiting`, or `blocked`.

- `waiting` means the child is waiting for something that will wake it (a test run, a pass, CI). The parent does not check the contract and does not nudge. It reports and waits for the next note.
- `blocked` means only Shaked can unblock it (SSO, a permission, a decision). The parent tells Shaked the exact step.
- `done` is the only status the parent checks against the contract.

This split answers the most common failure in the transcripts: a parent that nudged a child that was only waiting, or trusted a child that was not done.

## Why a script checks the block

`scripts/orc-check.sh` reads a child's report and prints `CONTRACT: met` or `CONTRACT: unmet` with the missing items. It is justified because every check in it is mechanical:

- the block is present and has the stage's required fields;
- the review verdict word is one of a fixed set;
- the paths it names exist;
- the commit SHA it names resolves in the repo;
- the design document's status line says `approved`.

Whether the tests are good, or the findings are right, is not mechanical. The script does not try. Those stay with Shaked and with the review stage.

## Why one nudge, then stop

The first miss is usually a child that stopped early. One message that names the missing items fixes most of them. A second miss means something is wrong that a third message will not fix: a broken tool, a wrong scope, an unclear ticket. Looping there burns tokens and hides the problem. So the parent stops and reports to Shaked with the two reports and the missing items.

For a stage the parent runs itself, the second try is its own fix of the missing items. For a child, the nudge goes to the **same** child with `SendMessage`, not to a new session:

- The child keeps its context and its partial work. A fresh session would redo it.
- The app refuses `start_session` on a turn that a session note or another automated event started ("Start sessions only on the user's own words to you here"). A contract check almost always runs on such a turn. A restart there would fail.

A new session is used only when the child is gone (archived, errored, or not reachable by id), and only on Shaked's own turn.

The attempt count lives in a small state file, so it survives a context compaction. Without it the parent could forget it already nudged and loop.

## When the parent starts the next stage on its own

A stage the parent runs itself needs no session, so when it passes its contract the parent goes on to the next stage in the same turn. Gates still stop it.

A child is different. The app allows `start_session` only on Shaked's own words. So when SPEC passes its contract on an automated turn, the parent proposes DESIGN as a card and says one line: what passed, and "say go to start design". When Shaked's own message already asked for the next stage, the parent starts it in that turn. After DESIGN passes, BUILD runs in the parent, so no card is needed.

This keeps the rule from the memory note `orchestrator-acts-on-every-session-note`: never only relay. Always verify, then advance or ask for the one go.

## Why every status is a table

Shaked asked for every status in table form. With several stages and PRs in flight, prose hides what is done and what waits on him. The memory notes say the same: `orchestrator-reports-include-pr-table` and `orchestrator-status-on-every-session-message`.

The parent sends a status when a stage's row changes (status, contract, or needs), when the PR table changes, when a nudge is refused, when a `waiting` note names a new `waiting_for`, and when Shaked asks. Any other note is recorded but sends nothing. Anthropic's Opus 5 prompting guide asks for updates only when something important happens or the direction changes, and a table on every unchanged note buried the ones that mattered. The parent still checks and records every note, so the rule `orchestrator-acts-on-every-session-note` holds.

Every status ends with:

1. **The stage table.** One row per stage of the ticket's track.

   | Stage | Session | Status | Contract | Needs you |
   |---|---|---|---|---|
   | SPEC | [w1-10-spec](#local_…) | done | met | — |
   | DESIGN | [w1-10-design](#local_…) | blocked | — | approve design doc |
   | BUILD | — | not started | — | — |

   `Status` is `not started`, `running`, `waiting`, `blocked`, `done`, `skipped`, or `stopped`. `Contract` is `met`, `unmet (nudged)`, `unmet (stopped)`, or `—`.
2. **The PR table**, when the ticket has a PR: one row per PR, with what it is, review state, CI, and whether it can merge now. The parent reads it fresh with one `gh` call per message and never copies an older table.
3. **A `Needs you:` line** with every action waiting on Shaked, or `nothing`.

Above the tables there are at most two short lines of prose.

## Gates that never move

These wait for Shaked's explicit words. The skill never batches them, skips them, or answers them for him:

- SPEC approval and DESIGN approval (`status: approved` in the context doc).
- A high-risk architecture stop in REVIEW. On a branch review fresh-review asks "say go"; in a stack review each PR that needs it reports `ARCH-PENDING`, and the stack session asks once for all of them. Both are `blocked`, not failures.
- Which review findings to fix.
- Each harvested learning bullet.
- Push, opening a PR, marking it ready, merging.
- Posting a review to GitHub (only on "post it", via `/post-review`), and any post to Slack, Confluence, or a PR.

## How fresh-review stack mode fits

Stack mode (fresh-review 0.24.0) coordinates itself: one session per PR, one question for all approvals, a fit check between the PRs, and one summary. The pipeline does not start or brief those sessions, and their last messages carry a `STACK REPORT` line, not a STAGE REPORT. Without session tools, stack mode prints the handoffs for the user to run. The REVIEW contract reads a `STACK REPORT` line only when a stage reviews one of those PRs.

## Why two verdict vocabularies

The pipeline reviews its own ticket branch, so fresh-review says `COMMIT`, `COMMIT-WITH-FIXES`, or `DO-NOT-COMMIT`. A PR review or a stack unit says `APPROVE`, `APPROVE-WITH-COMMENTS`, or `REQUEST-CHANGES`, and a stack unit can say `ARCH-PENDING`. The contract accepts both sets and maps them the same way.

## Preflight

The SessionStart hook `~/.claude/hooks/preflight.sh` already checks AWS SSO. The skill checks only what a run needs and the hook does not cover: the Asana MCP (ticket and closed check), `gh auth status`, and the session tools. If a child later reports an SSO error, the parent stops that stage and gives Shaked the exact command from the error, usually `aws sso login --sso-session vi-sso`.

A ticket that is closed (Asana task `completed`, or its PR merged) is skipped with one line.

## Research framing

When Shaked frames the ask as research or investigation, every stage is read-only on repos, and the parent does not propose BUILD, REVIEW fixes, or SHIP.

## Model

Every child starts with `model: "sonnet"` unless Shaked names another model. Stages the parent runs use the parent's own model.

## Files

| File | Why it exists |
|---|---|
| `skills/orchestrator/SKILL.md` | the parent's workflow |
| `skills/orchestrator/references/contracts.md` | the per-stage contracts, kept apart so Shaked can edit them |
| `skills/orchestrator/references/child-brief.md` | the stage table, the `STAGE REPORT` shape, and the brief template a child gets |
| `commands/orchestrate.md` | the desktop app runs commands, not plugin skills |
| `scripts/orc-check.sh` | the mechanical contract check |
| `scripts/orc-state.sh` | the attempt count and stage state, so they survive compaction |
| `tests/test-check.sh`, `tests/test-state.sh` | one suite per script |

No new dependency. The scripts need `bash`, `git`, and `python3`, which the repo's other scripts already use.
