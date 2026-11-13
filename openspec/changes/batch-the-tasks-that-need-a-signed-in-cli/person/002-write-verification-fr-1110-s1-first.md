Recommended: none
Blast-radius: contained
Command: none, then add a `Done: <YYYY-MM-DD> <who>` line here

# Write `verification/FR-1110/S1` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/person_queue_test.exs`; red while all three tasks are `external-action`. Then add the `machine` type and its classifier to `Gatehouse.OpenSpec.PersonQueue` by design D4. Verify S1 and the existing queue tests. Fault-injection plan: match only ``; the `mix test.live` task stays `external-action` and S1 fails. Oracle: a classifier that marks every attended task as `machine` passes the first two assertions and fails the third.

Task 2.1 of tasks.md.
