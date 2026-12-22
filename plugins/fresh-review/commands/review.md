---
description: Fresh-eyes code review — runs the fresh-review skill. Pre-commit review of your branch by default; PR review when given a PR number/URL or a "what does this change do" ask; stack mode when given several PRs or a Slack link that names them, which starts one review session per PR, asks once for the approvals, and sends one summary of the whole change; re-review of a PR reviews only what changed since its last review. Desktop-executable entry point for the skill.
argument-hint: "[PR number or URL, 're-review <PR>' after fixes, several PRs, a Slack link, or 'stack <PR>' for stack mode — or leave empty for a pre-commit review of your branch]"
---

Invoke the **fresh-review** skill via the Skill tool and hand it the user's request verbatim as its arguments:

$ARGUMENTS

Do not resolve the review mode, summarize, or pre-review anything yourself. The skill resolves its own mode (default pre-commit review, `pr` mode local or remote, re-review, or stack mode) from these arguments. Hand off immediately and let the skill drive the entire run.
