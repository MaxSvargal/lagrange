## 1. Spec Change Request

- [ ] 1.1 File a Spec Change Request from `openspec/templates/scr.md` under `openspec/changes/run-the-loop-the-same-on-every-host/scr/` adding the key `ledger` to the closed key list of `coding-loop/FR-140`, and noting that with a `ledger` the profile's `providers` come from the ledger. Verify it names the requirement, the wording asked for and this change. {no-behavior: request filed for a person; no logic}

## 2. Ledger

- [ ] 2.1 Write `coding-loop/FR-191/S1` to `S5` first in `packages/lagrange_loop/test/lagrange/loop/capacity_ledger_test.exs` against a test ledger database with two loop processes and two roles, S5 as a property over concurrent takes and releases; red with no ledger. Then add the `Lagrange.Loop.Capacity` domain and repo, the tables of design D1 with their multitenancy and row-level security, the lease transaction, heartbeats, expiry and `NOTIFY`, by design D1 and D2. Verify S1 to S5 and the tests of `schedule-coder-turns-across-credentials`. Fault-injection plan: check free lanes before locking the provider row; S5 finds a provider over its lanes under concurrency. Oracle: counting expired leases passes S1 and S5 and fails S3.
- [ ] 2.2 Write `coding-loop/FR-192/S1` to `S5` first in `packages/lagrange_loop/test/lagrange/loop/fair_order_test.exs`, the order as a pure function and S5 as a property; red with no order. Then add wants, their liveness and the order of design D3 to the lease transaction. Verify S1 to S5. Fault-injection plan: drop the division by priority; S2 gives the lane to `blog` and fails. Oracle: an order that keeps a stale want live passes S1 to S3 and fails S4. {tier: standard}
- [ ] 2.3 Write `coding-loop/FR-193/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/capacity_view_test.exs`; red with no ledger columns in `providers`. Then add the per-tenant view, `share --priority` within bounds and the tenant cap of `tune PROVIDER.lanes`, by design D5. Verify S1 to S3 and the existing `tune` tests. Fault-injection plan: include the other tenant's want's change name in the view; S1's no-change-name assertion fails. Oracle: setting the provider's lanes instead of the tenant's cap passes S3's `shop` assertion and fails its `blog` assertion.
- [ ] 2.4 Write `coding-loop/FR-194/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/capacity_join_test.exs`, S1 stopping the ledger's database between steps; red with no unreachable state. Then add the unreachable state, its notice and the one-time copy of design D6. Verify S1, S2 and `capacity_ledger_test.exs`. Fault-injection plan: fall back to the loop's own rows when the ledger fails; S1's no-new-turn assertion fails. Oracle: a copy keyed by time instead of row passes the first start of S2 and fails the second.

## 3. Host

- [ ] 3.1 Write `deployment/FR-245/S1` to `S4` first in `packages/lagrange_host/test/host_capacity_ledger_test.exs` over a fixture host repo; red with no provider rows in the host repo. Then add providers, grants and priorities to the host repo, the capacity database and roles to the cluster role, the sudo drop-in for provider accounts, the profile values per tenant and the ledger roles in the connection budget of `deployment/FR-205`. Verify S1 to S4 and `host_tenant_provisioning_test.exs`. Fault-injection plan: leave the ledger roles out of the budget sum; S4 passes the converge and fails. Oracle: refusing at install time passes S2's message and fails its no-change assertion.

## 4. Proof

- [ ] 4.1 {person: person/001-on-a-linux-host-with-two.md} On a Linux host with two tenants sharing two providers, run both loops for one hour and record in the design each tenant's leases and week share per provider, the longest lease transaction and the longest wait for a free lane, as `MEASURED` with an entry in `docs/agents/measurements.md`. Verify no provider's live leases ever passed its lanes in the recorded events. {no-behavior: a recorded run on a real host; the logic is graded by 2.1 to 3.1}

## 5. Gates

- [ ] 5.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate share-one-capacity-ledger-across-a-hosts-loops --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: gate}
