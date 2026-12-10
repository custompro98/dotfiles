---
name: handoff
description: Hand off a well-scoped unit of work to a coding agent in a new Herdr worktree workspace, driven by a written brief. Use when the user says "handoff", "hand this off", "herdr workspace" for a follow-up, "spin this out to another agent", or wants a proposal from the current session implemented in parallel on its own branch. Requires running inside Herdr (HERDR_ENV=1). Not for reviews in a pane (use review-in-pane) or for work the current session should do itself.
---

# Handoff

Turn work agreed in this session into a self-contained brief, open a Herdr worktree workspace on
a fresh branch, and point that workspace's agent at the brief. The current session keeps going;
the receiving agent owns implementation, review, and the PR.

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

## 3. Create the worktree workspace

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

## 4. Attach the agent

The workspace template may start an agent in the root pane on its own; `agent start` then fails
with `agent_pane_busy`. Check first:

```bash
herdr pane get <root-pane-id>
```

- An agent is present (`.result.pane.agent` set) and `idle`: name it with
  `herdr agent rename <root-pane-id> <name>`. Note the model it shows if visible.
- No agent, shell at its prompt: `herdr agent start <name> --kind <kind> --pane <root-pane-id>`.
- Anything else (blocked, working, unknown): read the pane and ask the user.

## 5. Send the brief

Keep the prompt short and point at the file:

```bash
herdr agent prompt <name> "Read the brief at <path> and implement it end to end as it describes. \
Work only in this worktree. Report <deliverables> when done." --wait --timeout 60000
```

A `timeout` here usually means the agent accepted the prompt and is still on a long first turn.
Confirm with `herdr agent get <name>` (`working`) before doing anything else; never resend the
prompt blindly.

## 6. Report to the user

Tell the user the workspace ID and label, branch, agent name and pane, brief path, and how to
check in (`herdr agent get <name>`, `herdr agent read <name> --source recent-unwrapped`).
Then return to the current work. Don't poll the agent, answer its approval prompts, or close the
workspace unless the user asks.
