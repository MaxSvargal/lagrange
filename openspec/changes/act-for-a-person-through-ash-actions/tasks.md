## 1. Actor reference

- [ ] 1.1 Add the `Lagrange.Scope.ActorSource` behaviour (`reference/1`, `load/2`) and the `:actor_source` seam in `lagrange_resource`, and bind it in `packages/lagrange_kernel/mix.exs` to a source that loads a `Lagrange.Accounts.User` and answers `:error` without a `Membership` in the tenant; verify with a kernel unit test of the bound source; oracle: loading the user without checking the membership loads `engine/FR-554/S2`'s removed person.
- [ ] 1.2 Add a change on `Run`'s `:admit_flow` and `:admit` writing `scope_snapshot["actor"]` from the action's actor, or `"platform"` for `actor: :platform`, and refuse a run with neither when `require_actor?` is set, naming the flow; verify with an admission test of the three cases; oracle: writing the snapshot only in `Flow.Runner.start/3` leaves a conversation run admitted through `:admit` with no reference.
- [ ] 1.3 Make `RoleContext.scope_for/1` reload the actor through the source and answer `{:error, :actor_unavailable}` for a reference that no longer loads, and fail the step before its executor runs; verify `engine/FR-554/S1` and `S2`; oracle: falling back to a tenant-only scope on a failed load runs S2's executor with a `nil` actor.

## 2. Actions and tools under the actor

- [ ] 2.1 Pass the arguments the action declares from the step's state in the action executor, and record `actor_ref` and `action_ref` on the stage with their migration; verify `engine/FR-555/S1`; oracle: running the action with `authorize?: false` approves S1's payment for the cashier.
- [ ] 2.2 Return each step's `actor_ref` and `action_ref` from `Flow.status/2`; verify `engine/FR-555/S2`; oracle: reading the actor from the run's snapshot instead of the stage names the run's starter when a later step ran as someone else.
- [ ] 2.3 Pass `scope:` from `scope_for/1` in the opts of every MCP `call/3` and in `run_tool/3`; verify `engine/FR-556/S3`; oracle: passing `[]` as `run_tool/3` does today answers S3's read with no rows under a policy that filters on the actor.

## 3. Model writes become asks

- [ ] 3.1 Add `action: {resource, action}` to the `tool` entity, exclusive with `implementation`, and `Lagrange.Engine.Tools.ActionTool` deriving the definition from the action's arguments and running a read action at once; verify `engine/FR-556/S3`; oracle: serving a read action through the proposal path opens an ask for S3's listing.
- [ ] 3.2 Record a write action's call on the stage's `action_ref` as proposed, run nothing, and open the step's ask with the proposal in `awaited`; verify `engine/FR-556/S1`; oracle: running the action on the call and asking afterwards posts S1's invoice before anyone approves.
- [ ] 3.3 Run the proposed action in the decide's transaction with the approver's scope, failing the decide on a policy error; verify `engine/FR-556/S2`; oracle: running the action after the decide commits closes S2's gate although the post was refused.
- [ ] 3.4 Add a verifier failing a flow that exposes a write action tool over MCP while a `:model` step declares no `ask`, naming the flow, the step and the action; verify with a compile test of such a flow; oracle: checking only the first `:model` step compiles a flow whose second model step has no ask.

## 4. Gates

- [ ] 4.1 Run `mix precommit` and `openspec validate act-for-a-person-through-ash-actions --strict`.
