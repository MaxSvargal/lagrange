## Context

- `mix gatehouse.lane.report` and `Gatehouse.OpenSpec.Lane`
  (`coding-loop/FR-153`) already derive head, commits, ticked tasks, ids,
  verdicts and notes, and `Gatehouse.LaneReport.describe/1` prints them.
- `Gatehouse.Verdicts` (`testing/FR-1034`) holds one row per gate verdict,
  keyed by tree; `precommit` rows record `ok` or `failed`.
- `Gatehouse.Push` pushes to `main` with a rebase on a moved branch
  (`verification/FR-1166`). It is for trunk and takes any remote and
  branch, so it is the wrong tool here: this command must be unable to
  name another ref.
- The git `pre-push` hook runs `mix openspec.check` for a non-trunk ref
  and stays in force.

## Decisions

### D1. A new task in `gatehouse_openspec`, not an option of `Gatehouse.Push`

The command needs the lane report's task and id fields, which only
`gatehouse_openspec` can read. It takes at most a PATH: no remote, branch
or force flag exists, so the allowed ref is not configuration. Rejected:
a `--lane` mode of `mix gatehouse.push` (one command with a trunk mode
that rebases and a lane mode that must not; one wrong flag away from
pushing `main`).

### D2. The checks, in order, each refusing with its fix

1. The branch is `git symbolic-ref --short HEAD`; it must start with
   `lane/` and name something after it. A detached head, `main`,
   `master` and any other prefix are refused ("fix: start lanes with
   `mix gatehouse.lane.new`").
2. `git status --porcelain --untracked-files=all` is empty; each path is
   named otherwise.
3. `Gatehouse.Verdicts.fetch(root, tree, "precommit")` for
   `git rev-parse HEAD^{tree}` has status `ok`. A missing row, a
   `failed` row (its first findings are printed) and a row of another
   tree are refused, naming `mix precommit`.
4. The remote `server` exists (`git remote get-url server`).

The order is cheapest and most dangerous first: nothing about the
network or the gate is read when the branch is wrong.

### D3. One plain push of one fixed refspec

`git push server HEAD:refs/heads/<branch>`, with no `--force`, no
`--no-verify`, no `--delete` and no other argument. A non-fast-forward
rejection is refused with `git ls-remote server refs/heads/<branch>`'s
sha named and nothing else done. After a successful push the command
reads `git ls-remote` and fails unless the remote branch is HEAD. When the
remote branch already is HEAD it skips the push, so a second run exits 0
(`coding-loop/FR-495/S6`).

### D4. The printed block is the report, not new text

The command calls `Gatehouse.OpenSpec.Lane.report/1` and prints the
hand-back block of `lagrange-lane-protocol/references/handback.md` from
it, with `Head: <sha> on <branch>` and a `Pushed: server <branch>` line
first. The agent adds what only it knows (decisions in the notes,
budget) in the final message as today.

### D5. The protocol and the push guard

The lane protocol rule becomes: never `git push` by hand; the lane's end
is `mix gatehouse.lane.push`, which is the push the orchestrator
requests; any other push, force or remote delete stays forbidden. The
rule that a lane runs one `mix precommit` and no `handback` or `prepush`
stays, because the command reads the `precommit` verdict.

## Reuse record

- `Gatehouse.OpenSpec.Lane`, `Gatehouse.LaneReport`, `Gatehouse.Verdicts`
  and the `pre-push` hook, unchanged.
- Rejected: reusing `Gatehouse.Push` (takes remote and branch, rebases);
  a shell script in the plugin (no tests in the gate suite).

## Enforcement

- `coding-loop/FR-495`: tests over a fixture repository with a bare
  `server` remote, a linked worktree and a `git` shim on `PATH` that
  records its argument lists, as `lane_done_test.exs` does.
- `coding-loop/FR-496`: a plugin text test, and the `prompt_names` step,
  which fails when a named mix task does not exist.

## Risks / Trade-offs

- [Agent reads "never push" first] the rule text and the command are in
  one bullet of the protocol's Git section, so the exception is read with
  the prohibition.
- [A stale precommit verdict after a tree change] the verdict is keyed by
  tree, so any change to the tree has no row and the push is refused.
- [Unattended runner lanes] a runner that commits each task has no use for
  the command; the protocol says it applies to lanes, as the commit rules
  do.

## Migration Plan

The command and its tests, then the skill text. Lanes in flight finish as
today and the orchestrator pushes them by hand until the skill reaches
them.

## Open Questions

None open; the proposal's Q1 and Q2 are decided as written there.

### Measurements

- Not measured: lanes pushed by hand. Task 3.1 counts them from the next
  run of at least five lanes.
