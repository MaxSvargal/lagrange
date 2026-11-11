## 1. The list

- [x] 1.1 Write `verification/FR-1188/S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/guards_test.exs`; red while no module reads `openspec/guards.txt`. Then add `openspec/guards.txt` with the ids of the requirements named in FR-1188, confirmed by `git grep` over `openspec/specs/verification`, and a reader that returns the guards a delta modifies or removes. Verify with `cd packages/gatehouse_openspec && MIX_DEPS_PATH=../../deps mix test test/gatehouse/open_spec/guards_test.exs`. Fault-injection plan: count an ADDED requirement as touching a guard; S3 fails on the add-only draft. Oracle: a reader that matches ids by prefix passes S1 and fails S3's unlisted modified requirement. {tokens: 25000}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/ids.ex -- `modified_ids/1` read ADDED sections too
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/guards_test.exs -- "a delta outside the list or only adding touches no guard"

## 2. The approval

- [x] 2.1 Write `verification/FR-1188/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/approve_guard_test.exs`; red while `--by orchestrator` approves the draft. Then add the guard case to `escalation/4` of `Gatehouse.OpenSpec.Approve`, print the ids, write `guards:` to `.openspec.yaml` and print them in `mix gatehouse.openspec.approve`. Verify with `cd packages/gatehouse_openspec && MIX_DEPS_PATH=../../deps mix test test/gatehouse/open_spec/approve_guard_test.exs`. Fault-injection plan: refuse for every actor; S2 fails because the person is refused. Oracle: a refusal without the `guards:` record passes S1 and fails S2's `.openspec.yaml` assertion. {tokens: 30000}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex -- the fallback `escalation/4` clause refused a guard-touching change for every actor
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/approve_guard_test.exs -- "a person approves and each change records its guards"
