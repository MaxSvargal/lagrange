## Why

The architectural review of 2026-12-07 found that a person commit
opens more than its words name.

- `Gatehouse.Instruct.record/4`
  (`packages/gatehouse/lib/gatehouse/instruct.ex:21`) commits the whole
  index with hooks off. `--covers` is written into the trailer but
  never compared with the staged paths. An instruction "these test
  rewrites are fine" can carry a staged `contract.yaml` past every gate.
- `Gatehouse.Ceilings.by_person/3`
  (`packages/gatehouse/lib/gatehouse/ceilings.ex:233`) passes a read-only
  path when every commit touching it carries `Approved-By: person`. It
  ignores `Approval-Rule`, `Covers:` and `Ceiling-Raise:`. Any person
  commit opens any path it touches.
- `Gatehouse.Base.instruction/3` and `Gatehouse.Base.person_commit/3`
  (`packages/gatehouse/lib/gatehouse/base.ex:513`) take trailers alone. They
  check neither that `Person:` authored the commit nor that it is listed
  in `persons:`. Any branch can write the trailers.
- No commit-msg rule refuses `Approved-By: person` on a commit made
  through the hooks. The person tasks commit with hooks off, so a
  message carrying the trailer that reaches the hook was hand-written.

The owner approved fixing this on 2026-12-07.

## What Changes

- `mix gatehouse.instruct` refuses when a staged path lies outside
  `--covers`. It refuses when `--covers` matches a path that
  `readonly` opens only by an approval (`openspec/changes/*/contract.yaml`,
  `openspec/specs/**`), and names `mix gatehouse.openspec.approve
  CHANGE --commit` instead.
- `Base.instruction/3` and `Base.person_commit/3` count a commit only
  when its `Person:` email is its author and is listed in `persons:` at
  the base.
- `Ceilings.by_person/3` counts a person commit for a path only under
  that commit's own rule. An instruction counts for paths its `Covers:`
  match. A by-name approval counts for paths under the change
  directories it changes. A ceiling raise counts for the ceiling file
  it names.
- The commit-msg step refuses a message with `Approved-By:` and names
  the three person tasks.

## Non-Goals

- Signing person commits. Trailers plus the author and `persons:` at
  the base remain the proof (`verification/FR-1302`).
- Changing who may approve, or adding persons.

## Capabilities

### Modified Capabilities

- `verification`: instruction bounds, author checks on person commits,
  per-rule passes in `readonly`, and the commit-msg trailer rule.

## Impact

`packages/gatehouse`: `instruct.ex`, `base.ex`, `ceilings.ex`,
`message_check.ex`, and their tests.

## Open Questions

- Decided 2026-12-07 (owner, "yes" to fixing both review parts now):
  this change is drafted and run at once.
