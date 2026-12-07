## Why

A person's archive commit never lands through the hotfix landing. The
orchestrator makes the archive commit of a finished change as the person
(`Approved-By: person`, `Approval-Rule: by-name`, `Person:`), and
`openspec archive` moves `openspec/changes/<c>/` under
`openspec/changes/archive/` and applies its deltas to `openspec/specs/**`.
The landing check then runs the `readonly` step of the merged tree on the
check host, where `GATEHOUSE_ACTOR` resolves to `agent`, so
`Gatehouse.Readonly` blocks every path the archive touched (RESHER
`rsarch-1202b` on 2026-12-02 and `rsarchp-1203` on 2026-12-03 are red for
this reason only). The step judges the actor running the check, not who
made the commits in the range
(`packages/gatehouse/lib/gatehouse/readonly.ex:64`,
`packages/gatehouse/lib/gatehouse/actor.ex:79`). A ceiling a person raised already passes
by the commits (`verification/FR-1277`); any other read-only path does
not.

## What Changes

- **A read-only path only persons changed passes, whoever runs the step
  (`verification/FR-9121`).** The `readonly` step passes a matching path
  when every commit between the base and HEAD that changes it is a person
  commit and the working tree leaves it as committed. A person commit is
  the one `verification/FR-1277` already defines: `Approved-By: person`
  and a `Person:` trailer whose email is the commit's author and is in
  the `persons:` list of `.gatehouse.exs` as the base holds it, so a
  range cannot list its own author. Any agent commit, or uncommitted
  edit, to the path still blocks it.
- `Gatehouse.Ceilings` walks the range once for both rules; the
  ceiling-only readonly pass (`raised_by_person?/3`) goes, since a raise
  commit is a person commit and the `ceilings` step still judges the
  value.

## Non-Goals

- Signed person commits (`know-who-drives-the-loop`): the trailers and
  the author stay the whole evidence until that lands.
- Editing a product's `persons:`: a product whose orchestrator commits as
  a server account lists that account's author email there itself.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-9121` (added).

## Impact

- `packages/gatehouse/lib/gatehouse/readonly.ex`, `packages/gatehouse/lib/gatehouse/ceilings.ex`.
- `packages/gatehouse/test/gatehouse/readonly_person_test.exs`.
