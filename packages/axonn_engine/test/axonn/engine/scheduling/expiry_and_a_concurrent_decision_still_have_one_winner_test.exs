defmodule Axonn.Engine.Scheduling.ExpiryAndAConcurrentDecisionStillHaveOneWinnerTest do
  @moduledoc """
  S3 -- `agents/schedule-from-the-resource/S3`.

  A gate can expire and be decided at (almost) the same moment: the trigger's
  scheduler enqueues an `:expire` job for a gate whose `expires_at` has just
  passed, and in the same window a human answers it through the ordinary
  `Axonn.Engine.Gates.decide/4` path. Only one of those two can win --
  `Gate`'s `:decide` and `:expire` actions both transition
  `:open -> ...` and both carry
  `{Axonn.Resource.Changes.RequireState, state: :open}` (S1's moduledoc), so
  whichever writer's `UPDATE ... WHERE state = 'open'` commits first moves the
  row out of `:open`, and the other's own `WHERE` clause then matches zero
  rows -- `Ash.Error.Changes.StaleRecord` for the trigger's non-atomic worker,
  mapped unconditionally to `{:cancel, :trigger_no_longer_applies}`.

  This test drives that race deterministically rather than by timing: enqueue
  the expire job while the gate is genuinely open and expired (so the read
  match is real), let the ordinary decide path win by running it first, then
  drain the queue.

  ## Which half grades the guard

  Not the drained job: AshOban's worker re-reads the gate through the
  trigger's `where`, which already excludes a decided gate. The second test
  is the guard's window: an `:expire` built from a read taken while `:open`,
  committed after the decision. `transition_state` passes the stale struct;
  only the `UPDATE`'s own `state = 'open'` refuses it.
  """
  use Axonn.Engine.Test.DataCase, async: true
  # guards: agents-runs requirement: a transition is settled by the update's own filter
  use Oban.Testing, repo: Axonn.Platform.TestRepo

  alias Axonn.Engine
  alias Axonn.Engine.Gates
  alias Axonn.Engine.Test.Generators
  alias Axonn.Engine.Test.Triggers

  @tag subject:
         "agents-runs/scheduling-expiry-and-a-concurrent-decision-still-have-one-winner/decision-lands-first-wins-race"
  test "a decision that lands first wins the race; the trigger's expiry is cancelled, not retried" do
    {gate, run} = open_expired_gate("s3")

    Triggers.enqueue_trigger!(gate, :expire)

    # The ordinary decide path wins the race by running first.
    assert {:ok, resumed_run} =
             Gates.decide(gate.id, :build, %{"approved" => true},
               scope: run_scope(gate),
               answered: true
             )

    result = Triggers.drain!()

    assert result.cancelled == 1
    assert result.success == 0
    assert result.failure == 0
    assert result.discard == 0

    # The decision won: the gate is decided, not expired, and the run moved
    # on rather than being expired out from under the decision.
    assert Engine.get_gate!(gate.id, authorize?: false).state == :decided
    assert resumed_run.id == run.id
    refute Engine.get_run!(run.id, authorize?: false).state == :expired
  end

  @tag subject:
         "agents-runs/scheduling-expiry-and-a-concurrent-decision-still-have-one-winner/expiry-built-read-taken-before"
  test "an expiry built from a read taken before the decision is refused by the row's current state" do
    {gate, run} = open_expired_gate("s3-stale")
    read_while_open = Engine.get_gate!(gate.id, authorize?: false)
    assert read_while_open.state == :open

    assert {:ok, _resumed_run} =
             Gates.decide(gate.id, :build, %{"approved" => true},
               scope: run_scope(gate),
               answered: true
             )

    assert {:error, error} = Engine.expire_gate(read_while_open, authorize?: false),
           """
           an expiry carrying a struct read while the gate was open overwrote a
           decided gate. The state guard is being checked against the struct in
           memory rather than in the UPDATE's own qualification -- see
           Axonn.Resource.Changes.RequireState.
           """

    assert Axonn.Engine.Transitions.refused?(error),
           "the late expiry must be refused as a lost race, got: #{inspect(error)}"

    assert Engine.get_gate!(gate.id, authorize?: false).state == :decided
    refute Engine.get_run!(run.id, authorize?: false).state == :expired
  end

  # --- helpers ----------------------------------------------------------------

  defp open_expired_gate(label) do
    tenant = Generators.Tenancy.active_tenant()
    {:ok, scope} = Axonn.Scope.for_tenant(tenant.id)
    project = Generators.Projects.project(owner_ref: tenant.id, name: label)
    thread = Engine.open_thread!(tenant.id, project.id, %{title: label}, scope: scope)

    run =
      Engine.admit_run!(
        %{
          tenant_id: tenant.id,
          thread_id: thread.id,
          project_id: project.id,
          route: :echo,
          instruction: label,
          scope_snapshot: %{"tenant_id" => tenant.id}
        },
        scope: scope
      )

    run = Engine.start_run!(run, %{current_stage: :shout}, scope: scope)

    stage =
      Engine.begin_stage!(
        %{run_id: run.id, role: :shout, attempt: 1, input: %{}},
        scope: scope
      )

    {:ok, gate} = Gates.open(stage, :echo_ack, scope: scope)

    gate =
      gate
      |> Ecto.Changeset.change(expires_at: DateTime.add(DateTime.utc_now(), -60, :second))
      |> Axonn.Platform.TestRepo.update!()

    {gate, run}
  end

  defp run_scope(gate) do
    gate = Engine.get_gate!(gate.id, authorize?: false)
    run = Engine.get_run!(gate.run_id, authorize?: false)
    {:ok, scope} = Axonn.Scope.for_tenant(run.tenant_id)
    scope
  end
end
