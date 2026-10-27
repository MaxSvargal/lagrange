defmodule Lagrange.Engine.Scheduling.OneStuckRecordDoesNotStopTheOthersTest do
  @moduledoc """
  S2 -- `agents/schedule-from-the-resource/S2`.

  The old sweep is one process walking
  every expired-open gate in a loop: whatever kills iteration N (an
  exception, a crash) takes N+1..end down with it, because there is no unit
  of work smaller than the whole tick. AshOban's per-record job is the fix --
  one gate per job, one job per row in `oban_jobs`, so a gate that cannot
  converge is exactly one `cancelled` row and every other gate's job runs
  and completes independent of it.

  Three gates, genuinely open and expired (matching the trigger's own read
  filter, same as S1): one is moved out of `:open` before the queue drains
  (the one way `RequireState` refuses an attempt, per S1's moduledoc), the
  other two are left alone. All three are enqueued, then drained together.
  """
  use Lagrange.Engine.Test.DataCase, async: true
  # guards: agents-runs requirement: a record that cannot converge is bounded and countable
  use Oban.Testing, repo: Lagrange.Platform.TestRepo

  import Lagrange.TestKit.Context, only: [scope_for: 1]

  alias Lagrange.Engine
  alias Lagrange.Engine.Test.Generators
  alias Lagrange.Engine.Test.Triggers

  @tag subject: "Lagrange.Engine/gate-cannot-converge-does-not"
  test "a gate that cannot converge does not block the others from converging" do
    stuck = open_expired_gate("s2-stuck")
    ok_a = open_expired_gate("s2-ok-a")
    ok_b = open_expired_gate("s2-ok-b")

    Triggers.enqueue_trigger!(stuck, :expire)
    Triggers.enqueue_trigger!(ok_a, :expire)
    Triggers.enqueue_trigger!(ok_b, :expire)

    # Move the one gate out of :open after enqueuing (so its job's read match
    # was real at enqueue time) and before the drain runs it.
    stuck
    |> Ecto.Changeset.change(state: :cancelled)
    |> Lagrange.Platform.TestRepo.update!()

    result = Triggers.drain!()

    assert result.cancelled == 1
    assert result.success == 2
    assert result.failure == 0
    assert result.discard == 0

    assert Engine.get_gate!(stuck.id, authorize?: false).state == :cancelled
    assert Engine.get_gate!(ok_a.id, authorize?: false).state == :expired
    assert Engine.get_gate!(ok_b.id, authorize?: false).state == :expired
  end

  # --- helpers ----------------------------------------------------------------

  defp open_expired_gate(label) do
    tenant = Generators.Tenancy.active_tenant()
    scope = scope_for(tenant.id)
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

    {:ok, gate} = Engine.Gates.open(stage, :echo_ack, scope: scope)

    gate
    |> Ecto.Changeset.change(expires_at: DateTime.add(DateTime.utc_now(), -60, :second))
    |> Lagrange.Platform.TestRepo.update!()
  end
end
