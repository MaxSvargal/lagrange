## Context

`mix gatehouse.fix` runs failed steps' fixes; `Gatehouse.Bookkeeping`
parses and lowers ratchet rows; `give-every-ratchet-an-owner-and-an-end`
gives every limit kind a headroom; `hand-back-a-lane-after-a-trial-merge`
moves the gate beside the agent with a `PreToolUse` refusal and a
`PostToolUse` run. This change uses those seams so the agent never edits
a derived file or a ratchet row.

## Decisions

### D1. Writers run before the commit, scoped by the staged diff

The `PreToolUse` commit hook runs `mix gatehouse.fix --staged`: the fix
of each step whose `paths:` match the staged files and whose fix is a
writer (`{:run, command}` with `--write`). It stages the writers' output.
A writer is fast and needs at most a compile, which the background gate
then reuses. Alternative: fix after the commit with an amend (rejected:
amending under the agent rewrites a commit it already reported).

### D2. Lowering on green, staged not committed

After a green background run (`hand-back-a-lane-after-a-trial-merge` D1),
`Gatehouse.Bookkeeping.lower_all/1` writes lowered rows and removes stale
debt rows, and stages them. The next commit carries them; the hand-back
refuses unstaged ratchet edits like any other. A red run writes nothing,
so a row never falls on a broken measure.

### D3. Tables in the build directory

`Gatehouse.Table` and `Gatehouse.Codemap` write to `_build/docs/` and
`mix gatehouse.brief --gates` and `--codemap` print them. The docs keep
the prose and a line naming the command. `make-the-gates-agree`'s
generated-file table loses the two rows.

## Reuse record

- `mix gatehouse.fix` and each step's `{:run, command}` fix for D1.
- `Gatehouse.Bookkeeping` and the kinds' headroom from
  `give-every-ratchet-an-owner-and-an-end` for D2.
- `Gatehouse.Table`, `Gatehouse.Codemap`, `Gatehouse.Brief` for D3.
- Rejected: a `pre-commit` framework hook manager (a second hook
  system); git `clean`/`smudge` filters for the tables (they run on
  checkout too and hide the source of a diff).

## Enforcement

- `testing/FR-1037` and `FR-1038`: hook and bookkeeping tests with
  fixture repositories.
- `testing/FR-1039`: the doc rule refusing a committed marker.

## Risks / Trade-offs

- [A slow writer at commit] only writers whose inputs the diff touches
  run; the api snapshot needs a compile the agent already did.
- [Agents read the tables in docs] the codemap prose names the brief
  command, and the lane brief prints both.

## Migration Plan

D3 first (removes conflicts at once), then D1, then D2.

## Open Questions

None.
