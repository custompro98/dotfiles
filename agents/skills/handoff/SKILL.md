---
name: handoff
description: Hand off a well-scoped unit of work to a coding agent in a new Herdr worktree workspace, driven by a written brief. Use when the user says "handoff", "hand this off", "herdr workspace" for a follow-up, "spin this out to another agent", or wants a proposal from the current session implemented in parallel on its own branch. Requires running inside Herdr (HERDR_ENV=1). Not for reviews in a pane (use review-in-pane) or for work the current session should do itself.
---

# Handoff

Turn work agreed in this session into a self-contained brief, open a Herdr worktree workspace on
a fresh branch, and point that workspace's agent at the brief. Run that agent on the cheapest
model that can do the brief. The current session keeps going; the receiving agent owns
implementation, review, and the PR.

Read the `herdr` skill for CLI semantics. Verify `test "${HERDR_ENV:-}" = 1` before any Herdr
command; if it fails, say so and stop.

## 1. Confirm scope

Hand off only work whose approach is already decided in this session: a proposal the user
accepted, a fix with a known root cause, a ticket-sized change. If key decisions are still open,
settle them with the user first; the receiving agent cannot ask this session's context.

Confirm with the user when unclear: branch name, base (default `origin/main`), and agent kind if
the workspace won't start one on its own.

## 2. Write the brief

Write it to a file outside any checkout so it is never committed:
`${TMPDIR:-/tmp}/<branch-slug>-brief.md`. The receiving agent starts with no context, so the
brief must stand alone. Use this shape, dropping sections that don't apply:

```markdown
# Brief: <one-line goal>

<How to run it: the repo workflow skill to follow (e.g. implement-issue as an in-thread handoff),
that it is already in the right worktree and branch and must not create another, and the
deliverable (e.g. independent review + draft PR).>

## Problem
<What is wrong and why it matters now, with the evidence gathered here: numbers, timestamps,
queries, before/after rates. Mark inferences as inferences.>

## Root cause
<What was verified, with file:line or package-path citations, so the agent doesn't re-derive it.>

## Change
<The agreed approach, a code sketch if one was written, and the reasoning to keep in comments.
Name claims the agent should re-verify against installed packages or live state.>

## Tests
<Required cases and where they live.>

## Constraints and environment notes
<Hard rules (never push to main, no infra changes, code-only), and gotchas this session hit:
tool version mismatches and their workarounds, how to run tests in this repo, cluster contexts.>

## Report back
<What to return: PR URL, test results, review outcome.>
```

Copy evidence and decisions from the conversation; don't summarize them away. Don't paste
secrets, tokens, or customer data into the brief.

## 3. Pick the model

The default model (Opus) is for judgement. A brief that already holds the decisions doesn't need
it. Choose the cheapest tier that can carry out the brief without making a decision the brief left
open:

| Tier | Use when the brief is | Examples |
| --- | --- | --- |
| Haiku | Mechanical. It names the exact files, follows a precedent in the repo, and states the expected result. Little or no code; nothing to debug. | git-ops manifests (management-command runs, image pins, config values), copying an existing pattern to another environment, version bumps, doc or comment fixes |
| Sonnet | A decided, ticket-sized code change. It needs code reading, tests and a few iterations, but no design calls. | A fix with a known root cause, a feature whose approach the brief settles, a migration that follows an existing one, addressing review comments |
| Opus | Open-ended, or costly to get wrong. | An unresolved root cause, cross-cutting refactors, multi-tenant data isolation, security, large-table DDL or data fixes, anything where the brief says "decide" |

- When unsure between two tiers, take the lower one if the brief has a precedent to copy and
  an expected result to check against; otherwise take the higher one.
- A brief that needs Opus only because it is vague needs a better brief, not a bigger model.
  Settle the open decisions with the user (step 1) and pick again.
- Effort follows the same logic. Add a variant (`#low` … `#max`) only when the tier's default
  doesn't fit.
- If the user named a model, use it.

Look up the model ID rather than guessing it: `opencode models | grep -E '/(haiku|sonnet|opus)$'`.
On this machine they are `claude-agent/haiku`, `claude-agent/sonnet` and `claude-agent/opus`.
Tell the user the tier and the one-line reason in the step 7 report.

## 4. Create the worktree workspace

```bash
git fetch origin
herdr worktree list --workspace "$HERDR_WORKSPACE_ID"
```

Worktrees are created from the repo's parent workspace, not from a linked worktree's workspace
(otherwise `linked_worktree_source`). Take `.result.source.source_workspace_id` from the list,
then:

```bash
herdr worktree create --workspace <source_workspace_id> --branch <branch> --base origin/main \
  --label <short-label> --no-focus
```

Read the new workspace and root pane from `.result.workspace.workspace_id` and
`.result.root_pane.pane_id`. Keep `--no-focus` so the user stays in this session.

## 5. Attach the agent on the chosen model

The OpenCode TUI has no model flag. It uses the model stored on its session, and a fresh TUI
creates no session until its first prompt, so a session can't be switched before the first turn.
Instead, create a session pinned to the model at the worktree path, and start the agent on it with
`--session`:

```bash
SESSION=$(opencode api post /api/session -d '{"title":"<branch>","model":{"providerID":"claude-agent","id":"sonnet"},"location":{"directory":"<worktree-path>"}}' | jq -r '.data.id // .id')
```

- Add `"variant":"low"` (etc.) inside `model` only if step 3 chose one.
- The worktree path is `.result.worktree.path` from step 4. If that field is missing, use
  `.result.workspace.worktree.checkout_path`.

The worktree hook usually starts an OpenCode agent in the root pane already, which makes
`agent start` fail with `agent_pane_busy`. Check first:

```bash
herdr pane get <root-pane-id>
```

- **An agent is present and `idle`, with no prompt sent yet.** Exit it with
  `herdr agent send-keys <root-pane-id> ctrl+c` twice, then check `herdr pane get` shows no agent.
  It has no session yet, so nothing is lost.
- **No agent, and the shell is at its prompt:** go straight to the start.
- **Anything else** (blocked, working, unknown): read the pane and ask the user.

Then start the agent on the session:

```bash
herdr agent start <name> --kind opencode --pane <root-pane-id> -- --session "$SESSION"
```

Confirm the pin with `opencode api get /api/session/$SESSION | jq -c .data.model`.

For another agent kind, pass that CLI's own model flag after `--`; for Claude Code that is
`-- --model sonnet`.

## 6. Send the brief

Keep the prompt short and point at the file:

```bash
herdr agent prompt <name> "Read the brief at <path> and implement it end to end as it describes. \
Work only in this worktree. Report <deliverables> when done." --wait --timeout 60000
```

A `timeout` here usually means the agent accepted the prompt and is still on a long first turn.
Confirm with `herdr agent get <name>` (`working`) before doing anything else; never resend the
prompt blindly.

## 7. Report to the user

Tell the user the workspace ID and label, branch, agent name and pane, model and why (step 3),
brief path, and how to check in (`herdr agent get <name>`, `herdr agent read <name> --source recent-unwrapped`).
Then return to the current work. Don't poll the agent, answer its approval prompts, or close the
workspace unless the user asks.
