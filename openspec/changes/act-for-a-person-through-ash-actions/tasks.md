## 1. Actor reference

- [x] 1.1 Add `Lagrange.Accounts.ActorPersister`, an `AshOban.ActorPersister` storing a `Lagrange.Accounts.User` as its resource, id and tenant, whose `lookup/1` answers an error without a `Membership` in that tenant; verify with a kernel unit test of the persister; oracle: loading the user without checking the membership loads `engine/FR-554/S2`'s removed person.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/accounts/actor_persister.ex -- `member?/2` with a tenant became `true` instead of `Binding.member?/2`
  Caught-by: packages/lagrange_kernel/test/lagrange/accounts/actor_persister_test.exs -- "a user removed from the company no longer loads"
- [x] 1.2 Add a change on `Run`'s `:admit_flow` and `:admit` writing `scope_snapshot["actor"]` through `AshOban.store_actor/3` from the action's actor, or `"platform"` for `actor: :platform`; verify with an admission test of the three cases; oracle: writing the snapshot only in `Flow.Runner.start/3` leaves a conversation run admitted through `:admit` with no reference.
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/run/lifecycle.ex -- `change(Lagrange.Engine.Run.Changes.RecordActor)` removed from `:admit`
  Caught-by: packages/lagrange_engine/test/lagrange/engine/run/record_actor_test.exs -- "a conversation run admitted through :admit names them too"
- [x] 1.3 Make `RoleContext.scope_for/1` reload the actor through `AshOban.lookup_actor/3` and answer `{:error, :actor_unavailable}` for a reference that no longer loads, and fail the step before its executor runs; verify `engine/FR-554/S1` and `S2`; oracle: falling back to a tenant-only scope on a failed load runs S2's executor with a `nil` actor.
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/roles/context.ex -- a reference that fails to load answered `{:ok, nil}` instead of `{:error, :actor_unavailable}`
  Caught-by: packages/lagrange_engine/test/lagrange/engine/flow/run_actor_test.exs -- "a removed person stops the run, not a stranger"

## 2. Actions and tools under the actor

- [x] 2.1 Pass the arguments the action declares from the step's state in the action executor, and record `actor_ref` and `action_ref` on the stage with their migration; verify `engine/FR-555/S1`; oracle: running the action with `authorize?: false` approves S1's payment for the cashier.
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/flow/runner.ex -- the action executor ran `Ash.run_action(authorize?: false)`
  Caught-by: packages/lagrange_engine/test/lagrange/engine/flow/actor_policies_test.exs -- "a flow cannot do what the person cannot"
- [x] 2.2 Return each step's `actor_ref` and `action_ref` from `Flow.status/2`; verify `engine/FR-555/S2`; oracle: reading the actor from the run's snapshot instead of the stage names the run's starter when a later step ran as someone else.
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/flow.ex -- `status/2` read each step's `actor_ref` from the run's `scope_snapshot`
  Caught-by: packages/lagrange_engine/test/lagrange/engine/flow/actor_policies_test.exs -- "each step names the person it ran as, not the run's current one"
- [x] 2.3 Pass `scope:` from `scope_for/1` in the opts of every MCP `call/3` and in `run_tool/3`; verify with an MCP test whose tool reads the scope it is handed; oracle: passing `[]` as `run_tool/3` does today hands the tool no actor.
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/mcp.ex -- `run_tool/3` called the tool with `[]` instead of the run's scope
  Caught-by: packages/lagrange_engine/test/lagrange/engine/mcp_scope_test.exs -- "a tool run as a stage body is handed the run's person"

## 3. Gates

- [x] 3.1 Run `mix precommit` and `openspec validate act-for-a-person-through-ash-actions --strict`.
