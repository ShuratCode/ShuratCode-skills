# Child brief

The parent fills this template for a child session (spec and design, or build when Shaked moved it to a child) and passes it as the `prompt` of `start_session`. Replace each `<…>`. Keep the stage line first, so the child runs the skill at once. A stage the parent runs itself uses the stage table and the STAGE REPORT block below, not the rest of the template.

## Template

```
<stage line, from the table below>

Ticket: <ticket id> — <ticket title>. Asana: <task URL>.
Branch: <branch>. Track: <small | medium | large>. Kind: <feature | bug | refactor | config | new-lane>.
Inputs: <paths and SHAs from earlier stages; a design the parent sketched goes here marked "not approved">.

Rules:
- Stay in this stage. Commit its output on the branch.
- Routine steps need no approval: reading code, running tests, lint and builds, editing and committing on this branch, and messaging the orchestrator.
- Push, a PR, a merge, auto-merge, and any post to GitHub, Slack or Confluence wait for Shaked's words.
- Spec and design approval, which review findings to fix, each learning bullet, and a high-risk architecture stop also wait for Shaked's words.
- <research framing only:> This is research. Read-only on every repo. No code changes.
- If AWS fails with an SSO or token error, stop and report status: blocked with the exact login command from the error.
- If a permission is denied, stop and report status: blocked with the denied action and the exact command Shaked can run.

Finishing work: keep going on anything that does not need Shaked. Route around ordinary obstacles, such as a flaky test, a wrong path or a missing fixture, and say what you did. Stop only for a real blocker: a gate above, a denied permission, an expired login, or a missing fact that changes the work.

Done: <the stage's done line, from the table below>.

Reporting — required:
At the end of each turn, send the orchestrator one SendMessage to <parent local_ id>. Its text ends with a STAGE REPORT block. A turn that ends while you wait for tests, a pass, CI, or a reply is status: waiting, with waiting_for. A turn that needs Shaked is status: blocked, with needs. Only the last turn, when Done is true, is status: done.

STAGE REPORT
ticket: <ticket id>
stage: <stage>
status: done | waiting | blocked
waiting_for: <only when waiting>
needs: <only when blocked>
commit: <sha>
next: <one-line handoff for the next stage>
<the stage's fields, copied from contracts.md>
END STAGE REPORT

A list field takes one item per line under it, each starting with "- ". Write the verdict and the findings in full.
```

## Stage lines

| Stage | Stage line | Done |
|---|---|---|
| small | Implement `<ticket>`, run the tests and lint, run `/fresh-review:review` and fix every blocker, then ask Shaked `Push, open the draft PR and turn on Auto-fix?`; only on his yes push, open the PR with `gh pr create --draft`, bind it with the `ccd_pr` tools, and turn on Auto-fix | Tests and lint pass, the review has 0 blockers, the draft PR is open, and Auto-fix is on. |
| spec | `/lattice:requirement-forge <ticket>` | Shaked approved the spec, and it is committed under `.lattice/requirements/`. |
| design | `/lattice:design-blueprint <ticket>`, then list the failure modes and the test matrix in the context doc | Shaked approved the design, the context doc says `status: approved`, and it is committed. |
| build (large) | `/lattice:code-forge <ticket> <scope>` | The code is committed, and the tests and lint ran and passed. |
| build (medium bug) | Plan mode first, then `/lattice:bug-fix <ticket>` | Same as build. |
| build (medium refactor) | Plan mode first, then `/lattice:refactor-safely <ticket>` | Same as build. |
| build (medium feature) | Plan mode first, then `/lattice:code-forge <ticket> all` | Same as build. |
| review | `/fresh-review:review` (add `--codex` when the build report said `codex: yes`) | The verdict and every finding are in the report. A high-risk architecture stop is status: blocked, needs: architecture go. |
| qa | Verify this branch in the Browser pane (`mcp__Claude_Browser__*`) with seed data only; save the report and screenshots under `qa/` | The QA result and its evidence files exist. |
| harvest | Harvest learnings and prune the requirements index for `<ticket>` (`/lattice:learning-harvest`) | Each learning bullet has Shaked's yes, and the index is pruned or left as is. |
| ship | Push, open the PR with `gh pr create --draft`, bind it with the `ccd_pr` tools, and turn on Auto-fix | The draft PR is open, and Auto-fix is on. |

## start_session inputs

| Input | Value |
|---|---|
| `initiation` | `user_asked` on Shaked's own turn; otherwise propose with `own_initiative` |
| `title` | `<ticket> <STAGE>: <short ticket title>` |
| `name` | `<ticket lower>-<stage>`, for example `r-3182-build` |
| `context` | `fresh` |
| `model` | `sonnet`, unless Shaked named another model |
| `use_worktree` | `false` when the parent started in its own worktree: the child works there, on `<branch>`, and the parent edits nothing while it runs. When the parent used `EnterWorktree`, `true` with `source_branch: <branch>` (the app refuses `false` there); the parent merges the child's branch when it is done. |
| `background` | the ticket id, the track, and one line per finished stage with its commit |
