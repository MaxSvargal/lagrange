## Context

`make-the-gates-agree` records a pass per commit for `mix prepush`;
`prepare-the-checkout-a-session-opens` gives the plugin a SessionStart
hook; `prepare-a-worktree-once-per-lock` prepares a lane. What remains
is the end of a lane, and the commit gate's place in the agent's time.

## Decisions

### D1. Background gate through the PostToolUse hook

The `PreToolUse` precommit hook becomes two parts: `PreToolUse` refuses
a commit whose parent's verdict is red (a file read, milliseconds), and
`PostToolUse` on a successful `git commit` starts `mix precommit` detached,
writing `_build/gates/verdicts/<sha>`. Alternative: a git
`post-commit` hook (rejected: it runs for people too, who expect the
foreground gate).

### D2. Trial merge in a throwaway worktree

`git worktree add --detach <tmp> <head>`, `git merge --no-commit <base>`,
then the whole-tree checks with the lane's deps and build copied by the
`prepare-a-worktree-once-per-lock` cache. The lane's worktree is never
touched. `review-and-land-a-finished-change` calls the same function before
its compare-and-swap.

### D3. Renumber drafts, never approved work

`mix openspec.id.next` already accounts for in-flight claims; collisions
still arise from lanes cut at the same time. Renumbering a draft is
cheap and safe; renumbering an approved id would break a promise, so it
fails (`verification/FR-1031/S2`). Gaps stay.

### D4. Per-repo settings, and naming the mismatch

Lagrange's `.claude/settings.json` enables the plugin and adds a
`PreToolUse` guard for `contract.yaml`. A session's hooks come from its
project directory, so a lane started from another repository's session
cannot load them; the plugin's SessionStart script compares
`$CLAUDE_PROJECT_DIR` with the checkout found from `cwd` and says so.
Starting lanes from a Lagrange session is the orchestrator's fix.

### D5. Brief by change

`Gatehouse.Brief` already prints a context's needs. `--change` maps the
paths a change's `tasks.md` and `proposal.md` Impact name to contexts and
prints each brief, plus the doc rule paragraphs whose `paths:` match.

## Reuse record

- `git worktree` and `git merge --no-commit` for D2.
- `Gatehouse.Brief` for D5; `Gatehouse.Graph.Contexts` for path to
  context.
- `mix openspec.id.next` and `mix gatehouse.openspec.ids` for D3.
- Claude Code hooks (`PreToolUse`, `PostToolUse`, `SessionStart`) and
  `.claude/settings.json` for D1 and D4.
- Rejected: a CI merge queue (no CI holds the lanes; they are local);
  `git rerere` for id conflicts (ids collide without textual conflict).

## Enforcement

- `testing/FR-1033` to `FR-1036` and `verification/FR-1031` are tests in
  gatehouse and gatehouse_openspec with fixture git repositories.
- `docs/agents/gates.md` T4 names `mix gatehouse.handback`.

## Risks / Trade-offs

- [A red verdict found late] the next commit or the hand-back refuses
  it, so a red commit cannot reach `main` unseen; the cost is one commit
  of distance.
- [Background load] the verdict job takes the `Gatehouse.Budget` slot,
  so parallel lanes do not oversubscribe the machine.

## Migration Plan

Settings and the session check first (no behaviour change), then the
hand-back command, then renumbering, then the background gate, then the
brief.

## Open Questions

None.
