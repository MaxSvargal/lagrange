## Context

Agents ran `mix openspec.check` 323 times in the sampled transcripts,
4.1 hours in all, about 46 s a call. On this tree a run took 29 s, and
17.7 s of it was two checks: `change files` (11.2 s) and
`openspec.status.check` (6.5 s). Both spent the time on one git
subprocess per open change, not on reading the tree. `precommit`
already returns at once on a tree it passed (`testing/FR-1113`);
`openspec.check` had nothing like it.

## Decisions

### D1. Reuse the verdict record, keyed by tree and fork

`openspec.check` appends an `openspec.check` row to
`Gatehouse.Verdicts` after a green run, with the tree hash from
`Gatehouse.Gates.tree_hash/1` and `base`, the fork commit
`Gatehouse.Base.fork/2` names, `actor`, and `source`, a hash of every
`.beam` of `lagrange_ops` and the packages it takes by path. A run whose
tree, source, fork and actor match a green row prints
`openspec.check: passed on tree <short>, nothing to rerun`.
The fork is in the key because `unreserved ids` and the agent-approval
part of `openspec.status.check` read the diff from it: one tree on
another fork can fail them. The actor is in the key because an agent
fails findings a person is only warned of. The source is in the key so a
changed check never reuses a pass of the old one, even on a build
the tree hash does not see. No second cache.

### D2. Fix the two slow checks at the root; scope nothing else

`change files` lists every open change with one `git ls-files` walk of
`openspec/changes` instead of one per change. The agent-approval part
of `openspec.status.check` reads only the `.openspec.yaml` files
`Gatehouse.Base.changes/2` lists: a file the diff does not touch equals
its base, so it cannot turn `approved` in the diff. That is the same
finding set, not a narrower one.

A general diff scope for the per-change checks would save under 1 s on
this tree (each is 0.3 s or less) and would miss a finding when the
check's code or settings change while the changes do not. It is not
built.

| Check | Scope | Before s | After s | Why |
|---|---|---|---|---|
| change files | whole | 11.2 | 0.4-1.8 | one walk, not one per change |
| openspec.status.check | approval: diff | 6.5 | 0.3-0.6 | untouched yaml equals base |
| unreserved ids | diff | 0.1 | 0.3 | already reads the diff |
| change shape | whole | 0.2 | 0.3 | cheap; scoping saves nothing |
| consumers | whole | 0.2 | 0.2 | cheap |
| proposed contract | whole | 0.2 | 0.2 | cheap |
| ticked without a contract | whole | 0.1 | 0.2 | cheap |
| contract test location | whole | 0.0 | 0.0 | cheap |
| pending graders | whole | 0.1 | 0.2 | cheap |
| person files | whole | 0.2 | 0.3 | cheap |
| scr status | whole | 0.0 | 0.0 | cheap |
| openspec validate | whole | 2.1 | 1.2 | one CLI run; global ratchet |
| openspec.ids.check | whole | 0.3 | 0.4 | collisions are global |
| scenario links | whole | 1.3 | 0.8 | links cross changes |
| spec bytes | whole | 0.0 | 0.0 | reads specs only |
| archive index, binaries | whole | 0.2 | 0.3 | archive is global |
| obligation lock | whole | 0.2 | 0.2 | specs are global |
| spec refs, cited ids (x2) | whole | 1.8 | 2.3 | code cites any id |
| archived scenarios promoted | whole | 0.0 | 0.0 | archive is global |
| ash sync, evidence | whole | 0.5 | 0.7 | global by nature |
| gates.check, tier table | whole | 0.0 | 0.0 | global by nature |
| docs.rules, bookkeeping.*, raise decided | whole | 0.4 | 0.7 | global |

Before is `before1.log`, after is the run after one `tasks.md` edit;
steps not named in the table round to 0.0 in both.

### D3. The push path always runs every check

`.githooks/pre-push` runs `mix openspec.check --all` and the `prepush`
step is `openspec.check --all`, so a push and `mix prepush` never read
a verdict. A broken change outside the branch's diff still fails there
(`testing/FR-1172/S3`).

## Measurements

`GATEHOUSE_ACTOR=agent`, `/usr/bin/time -p mix openspec.check` in the
lane worktree, warm `_build`:

| Run | Before s | After s |
|---|---|---|
| cold | 29.2 | 16.8 |
| second run, unchanged tree | 28.5 | 2.4 |
| after editing one change's tasks.md | n/a | 15.8 |
| tasks.md restored, tree passed before | n/a | 2.7 |

About 6 s of a full run is Mix start and loading the tree. The cold
"after" run includes 2.3 s of `git ls-remote` to the id remote, which
`unreserved ids` makes once a branch adds a requirement id; the
tasks.md runs had `GIT_ALLOW_PROTOCOL=file`, so it failed at once.

## Risks / Trade-offs

- [The verdict covers the tree and fork, not the remote id claims or
  the local reservation file] -> The push path runs `--all`, and
  `unreserved ids` there reads both.
- [A change directory whose name starts with `.` is not listed by
  `change files`] -> `Tree.load/2` does not load it as a change
  either.
