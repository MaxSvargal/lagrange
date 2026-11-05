## 1. Durable listeners

- [x] 1.1 Write `durable_listener_actor_test.exs` first: S1 to S3 red on `main`, and S3 red only because `member?(_user, nil)` answers `true` (`actor_persister.ex:31`). Then check the loaded actor against the job's tenant at the listener's entry point, add a property over generated tenants, users and memberships, and verify `engine/FR-570/S1`, `S2` and `S3`. Oracle: a check that reads only the stored map's `tenant_id` passes S1 and S2 but lets S3's action run.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/outbox/listener.ex -- `acting_for_member?/1` answered `is_struct(user) or Binding.member?(user, tenant)`, trusting any loaded user
  Caught-by: packages/lagrange_engine/test/lagrange/engine/durable_listener_actor_test.exs:60 -- "a member who left before the job ran is not acted for"

## 2. Outbox

- [x] 2.1 Write `recorded_per_tenant_test.exs` first, red on `main` for S1. Then add the tenant to `Lagrange.Outbox.recorded?`, raise for a tenant-scoped effect without one, pass the tenant from `Lagrange.Resource.Effects.Outbox` and `Effects.Testing`, and add an upgrade step naming each product call site of `recorded?/2`. Verify `platform/FR-140/S1` and `S2`. Oracle: filtering by tenant only when one is given passes S1 and fails S2.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/outbox.ex -- the nil-tenant clause's raise check became `if false`, filtering by tenant only when one is given
  Caught-by: packages/lagrange_kernel/test/lagrange/outbox/recorded_per_tenant_test.exs:40 -- "a tenant effect asked about without a tenant raises naming it"
  Fault-injection: packages/lagrange_kernel/lib/lagrange/product/upgrade.ex -- `call_sites/2` kept one call per file (`Enum.uniq_by(&elem(&1, 0))`)
  Caught-by: packages/lagrange_kernel/test/mix/tasks/outbox_tenant_upgrade_test.exs:42 -- "each call of recorded?/2 gets its own notice naming its file and line"

## 3. Compensation after a lost actor

- [x] 3.1 Write `actor_gone_compensation_test.exs` first, red on `main` for S1 because the detail lacks `compensation_pending`. Then record the pending compensations on an `:actor_unavailable` failure and add the compensation call through `RoleContext.step_scope/1` and the runner's `compensate/2`. Verify `engine/FR-571/S1`, `S2` and `S3`. Oracle: a call that checks membership but not the run's policies passes S3 for a non-member and still lets a member without the permission compensate, so S2's permitted-member setup must also hold a member who is refused; and clearing the list before running instead of after each result runs S2's compensation twice after a crash.
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/run.ex -- the `:compensate` policy authorized `always()`, checking membership but not the run's policies
  Caught-by: packages/lagrange_engine/test/lagrange/engine/flow/actor_gone_compensation_test.exs:79 -- "a member the policies permit undoes it once, as themselves; a refused member undoes nothing"
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/flow/left_work.ex -- `as_member/2` built the scope with `Lagrange.Scope.for_tenant/2`, skipping `step_scope/1`
  Caught-by: packages/lagrange_engine/test/lagrange/engine/flow/actor_gone_compensation_test.exs:98 -- "a user outside the run's tenant is refused and nothing is undone"
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/flow/left_work.ex -- the pending check went, both before the lock and under it
  Caught-by: packages/lagrange_engine/test/lagrange/engine/flow/actor_gone_compensation_test.exs:79 -- "a member the policies permit undoes it once, as themselves; a refused member undoes nothing"

## 4. Gates

- [ ] 4.1 Run `mix precommit` and `openspec validate close-the-tenant-gaps-of-durable-listeners --strict`.
