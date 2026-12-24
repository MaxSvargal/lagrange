## 1. Owners and approval

- [ ] 1.1 Write `verification/FR-1136/S1` to `S5` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/approve_owners_test.exs` over fixture changes; red with no `owners:` handling. Then add `Gatehouse.OpenSpec.Owners` (settings, touched capabilities, `waiting/2`) and the `approved_by:` record and status decision of design D2 and D3 to `Gatehouse.OpenSpec.Approve`, and the stale-entry finding to `mix openspec.check`. Verify S1 to S5 and the existing approve tests. Fault-injection plan: count an orchestrator approval for every capability; S4 approves the change and fails. Oracle: a status set on the first owner's approval passes S3 and fails S1. {tier: standard}

## 2. Overlaps

- [ ] 2.1 Write `verification/FR-1137/S1` to `S4` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/overlaps_test.exs` with fixture repositories holding branches; red with no `Gatehouse.OpenSpec.Overlaps`. Then add the module by design D4, reusing the branch reading of `Gatehouse.OpenSpec.Ids` and the `depends_on` reach of `Status`, wire it into `mix openspec.check` and `approve`. Verify S1 to S4. Fault-injection plan: ignore `depends_on`; S2 still reports. Oracle: a scan of the checkout alone passes S1, S2 and S4 and fails S3. {tier: standard}
- [ ] 2.2 Write `verification/FR-1137/S5` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/person_queue_test.exs`; red with no overlap item. Then add the item and the `--person` filter to `PersonQueue` and `mix gatehouse.openspec.person`. Verify S5 and the existing queue tests. Fault-injection plan: drop the owner filter; a non-owner sees the item in S5's companion assertion. Oracle: an item with no command passes the listing and fails S5's command assertion. {tier: standard}

## 3. Inbox routing

- [ ] 3.1 Write `coding-loop/FR-175/S1` to `S5` first in `packages/lagrange_loop/test/lagrange/loop/inbox_owners_test.exs` with the scripted agent and a fixture persons file; red with no `capability_owners`. Then add `capability_owners` to person items, the email join of design D7, `addressees` and the `on_wait` input of design D6, the unmatched owners in `status`, the `inbox --for person NAME` filter and its MCP tool, and record the answering person by design D5. Verify S1 to S5 and `coding-loop/FR-183`'s tests. Fault-injection plan: refuse an answer from a non-owner; S3 fails. Oracle: concatenating `owner` and `capability_owners` without removing duplicates passes S1 and fails S4, and an exact-case email match passes S1 and fails on `Ana@x`. {tier: standard}

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate give-each-capability-an-owner --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
