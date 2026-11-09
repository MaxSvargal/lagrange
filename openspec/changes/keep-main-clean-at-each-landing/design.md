## Context

A gate run on `main` prints the same warnings whatever the diff: three
`bytes.ceiling` rows over their limit, and the `prompt_names`,
`complexity` and `rule_tests` steps. `verification/FR-1092`
(`budget-the-ratchets-with-headroom`) scopes a limit's warning to the
step whose diff touched it, and `testing/FR-929` gives every debt row an
owner and an end. Neither covers a warning that is not a debt row, and
nothing compares the warnings of a landing with those of the base.

On the lane side, `testing/FR-1060` (`keep-lanes-from-filling-the-disk`)
removes a landed lane's clean worktree and then its branch; it starts
from `git worktree list`, so a landed branch with no worktree is never
seen. The lander of `land-every-lane-through-one-queue` (on
`lane/agent-throughput`) removes the lane it landed, and the drift report
of `see-the-unlanded-lanes` (on its own lane) lists unlanded lanes but
asks nobody. Those two drafts are named in prose here and added to
`depends_on` at the trial merge that brings them in.

## Goals / Non-Goals

Goals: every standing warning has an owner and a date; a landing cannot
add one; a run prints only what is new; landed lanes leave at each
landing; old unlanded lanes reach a person with an answer to accept.

Non-goals beyond the proposal: paying warnings; deleting a branch the
base does not hold; remote refs.

## Decisions

### D1 - The register is a TSV with debt-row comments

`step<TAB>key  # owner: <change> until: <date>` reuses the comment of
`testing/FR-929` and the deadline reader of `verification/FR-1068`
(`#.*\bowner:\s*(\S+)\s+until:\s*(\d{4}-\d{2}-\d{2})`), so the person
queue reads the register with no new code. Alternative rejected: one
row per warning in `bytes.ceiling` and each step's own baseline, which
spreads one question over five files and leaves the steps without
baselines unregistered.

### D2 - A warning's key is its first path, else its digit-free text

A step prints prose. The first token that is a repository path, or a
row key of a baseline, is what a person means by "this warning"; a line
with neither is keyed by its text with each digit run replaced by `N`,
so a count that moves keeps its key. Alternative rejected: a hash of the
full line, which changes whenever a number does and would make every
ratchet move a new warning.

### D3 - The landing compares, the gates fold

The comparison runs once per landing, inside the full run the lander
already does on the merged tree, so it adds no run. Every gate folds
known warnings through `Gatehouse.Report`; the comparison and the fold
share `Gatehouse.Warnings.classify/2`, which splits a run's results into
known and new.

### D4 - Idle rows fail only on a full run on the base

A diff-scoped run does not run every step, so a row it did not see is
not evidence of payment. Only a full run on the base, the land and
nightly runs, judges idle rows; `mix fix` deletes them by the same
`classify/2`.

### D5 - The sweep extends prune, then lists by age

`Gatehouse.Lanes.Sweep.run/1` calls `Gatehouse.Lanes.Prune` unchanged,
then lists local branches by `lanes: [branches:]`, keeps those a
worktree holds, and deletes the rest the base holds with `git branch -d`.
The held test is the one `testing/FR-1060` already defines (ancestor of
the base or empty `git cherry`), so a squash-landed lane goes too. The
stale section and the `stale-lane` item read the same list; ages come
from the tip's committer date.

### D6 - An abandoned lane asks once, with the cheapest safe answer

`git merge-tree --write-tree` answers "would it merge" without touching
a worktree. A clean merge means the work can land by the normal
hand-back, so that is the recommendation; a conflict means the lane has
been passed by and closing it is cheaper than reviving it, so the item
prints the delete for the person, and no platform command runs it.

## Reuse

- `Gatehouse.Lanes.Prune` (`testing/FR-1060`): called first by the sweep,
  unchanged.
- `Gatehouse.OpenSpec.PersonQueue` and its deadline reader
  (`verification/FR-1068`): reads the register; gains the `stale-lane`
  type.
- `Gatehouse.Report`: gains the known-warnings line; its table and
  status words are unchanged.
- `Gatehouse.Check`: the `warnings` step is one, with findings naming
  path and fix.
- `Gatehouse.Branches` (`see-the-unlanded-lanes`, on its lane): replaces
  the sweep's own ref read when it lands.
- The lander (`land-every-lane-through-one-queue`, on
  `lane/agent-throughput`): calls the sweep and the comparison; its
  one-lane removal is deleted in favour of the sweep.
- `Gatehouse.OpenSpec.Metadata`: tells an open change from an archived
  one for the owner check.

## Enforcement

The `warnings` step runs in every rung that runs a full step set and in
`precommit` when the diff touches the register. The landing refuses an
unregistered warning (`verification/FR-1124`). Expired, orphaned and
idle rows fail the step (`verification/FR-1125`). The sweep runs after
every landing (`coding-loop/FR-158`); stale lanes reach a person through
`mix gatehouse.needs_person` (`coding-loop/FR-160`).

## Risks / Trade-offs

- [A step's wording changes and every row's key moves] -> the change
  that rewords a step updates its rows in the same diff; `mix
  gatehouse.warnings` prints the new keys to copy.
- [Seed rows hide the debt they record] -> each row expires on a date,
  and the person queue asks 30 days ahead.
- [A sweep deletes a branch an agent was about to reuse] -> only branches
  the base holds go, so no commit is lost; the agent recreates the
  branch from the base.
- [Two landings sweep at once] -> `git branch -d` on a deleted ref fails
  and is printed; the landing's outcome is unchanged (`coding-loop/FR-158/S4`).

## Migration Plan

1. Land the register with one row per warning a full run on `main`
   prints, owners and dates by the proposal's Q3, and the `warnings` step
   advisory.
2. Turn the fold on in `Gatehouse.Report`.
3. Turn the landing comparison and the step to failing.
4. Land the sweep; run `mix gatehouse.lanes.sweep` once on the shared
   repository, which deletes the landed branches standing today.

## Open Questions

None that change the specs; the proposal's Q1 to Q5 carry recommended
answers.
