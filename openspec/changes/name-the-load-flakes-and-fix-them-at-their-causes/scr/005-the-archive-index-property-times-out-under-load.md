# SCR-005: the archive index property times out under load

Status: accepted

Accepted 2026-11-24 by person (owner: apply all proposals)

## Trigger

Signature: flake-reproduced
Criterion: tasks.md task 3.6 (its 20 of 20 verify) and task 4.1 (its oracle)
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

> - [ ] 4.1 Run the harness with `--repeat 20 --load 2` on [...]
> `archive_index_test.exs` [...]. Oracle: a failure here reopens the
> matching flake as a task of this change with its own hypothesis, so the
> task is not ticked with a failure unrecorded.

## Why the loop cannot satisfy it

The 3.6 verify, two side-by-side copies of `mix gatehouse.flake
packages/gatehouse_openspec/test --repeat 20 --load 0` on 2026-11-06 at a
1-minute load of 72 to 36 on 14 schedulers, passed 18 of 20 and 17 of
20. No failure touched a `:tmp_dir` path. All five were the property
"every added id appears in exactly one row's added column" in
`archive_index_test.exs`, stopped by ExUnit's 60 s timeout: each stack
was a snapshot inside `:file.call/2`, `File.mkdir_p!/1` or
`ArchiveIndex.render/1`, not a raised `File.Error`. Alone the property
takes 0.3 s.

Hypothesis H13: each of the property's 30 runs wrote a fixture archive
and read it back through the VM's one file server, so its wall is set by
every other async test's file calls queued on that server, not by the
code it checks. Under a loaded machine 30 runs outlast the timeout.

4.1's oracle says this reopens the flake as a task of this change with
its own hypothesis. No task exists for it, and 3.6 cannot verify 20 of 20
while it fails.

What this lane did:

- Confirmed H13: with a 500 ms pause in `TreeFixture.put/3`, the old
  property fails with `ExUnit.TimeoutError` "property timed out after
  60000ms", stopped inside `put/3`; the new one passes in 2.0 s, the
  pause paid only by the module's setup.
- Fix: `ArchiveIndex.render/1` reads each archived change's files once
  and hands them to `render_changes/1`, which reads no disk. The property
  renders changes it holds in memory. The disk path stays covered by
  `verification/FR-075/S1` and `S2`, which read the setup's archive.
- Verify: the 5 tests of `archive_index_test.exs` and the 12 of
  `roadmap_test.exs` pass.
- Fault-injection: packages/gatehouse_openspec/test/support/tree_fixture.exs --
  a 500 ms pause in put/3
- Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/archive_index_test.exs:104
  -- the old property times out at 60 s; the new one passes in 2.0 s
- Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_index.ex --
  row/2 kept only the first id of each column
- Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/archive_index_test.exs:104
  -- "every added id appears in exactly one row's added column" (the four
  example tests pass)

## Fault layer

Plan

The change's task list lacks this flake. The fix itself is Code layer and
is done.

## Proposed replacement

> - [ ] 3.14 `packages/gatehouse_openspec/test/gatehouse/open_spec/archive_index_test.exs` "every added id appears in exactly one row's added column", hypothesis H13 (30 runs of fixture writes and reads queued on the VM's one file server against the 60 s timeout). Injection to try: a 500 ms pause in `TreeFixture.put/3`. The fix renders changes held in memory through a disk-free `ArchiveIndex.render_changes/1`. Verify as above, and by the 3.6 pair.

## Behavior change?

**NO**

`render/1` gives the same text; it now reads each change's files before
building its row.

## Blast radius

contained
Capabilities affected: verification

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/verification/spec.md
- [x] tasks.md (add 3.14 as above)
- [x] tests for task 3.14, in `archive_index_test.exs`

## Alternatives considered

- Fewer `max_runs`: rejected, it buys time by checking less, and the wall
  would still follow the file server's queue.
- A longer `@tag timeout:`: refused by the change's method.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: accept as recommended; task 4.1's oracle reopens the flake as a task and none exists, and the fix is on main (ArchiveIndex.render_changes/1 reads no disk), so task 3.14 records H13 with its evidence and stays open for a rerun on the current base.
