defmodule Lagrange.Engine.StageLeaseTest do
  @moduledoc """
  The stage lease on `Lagrange.Engine.Run` (`agents/FR-244`): generated
  interleavings of take,
  renew, release and a lapse by two holders, checked against a model after
  every step.

  What is graded:

  - a take succeeds exactly when no lease is live, so at most one holder has
    a live lease at any point;
  - a renewal by anyone but the holder changes nothing, holder or expiry;
  - a release filtered on its holder clears only that holder's lease.
  """
  use Lagrange.Engine.Test.DataCase, async: true
  use ExUnitProperties

  import Lagrange.TestKit.Context, only: [scope_for: 1]
  import Lagrange.Engine.Test.SharedHelpers, only: [start_jobs: 1]

  require Ash.Query

  alias Lagrange.Engine
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.Changes.SettleLapsedStage
  alias Lagrange.Engine.StageLease
  alias Lagrange.Engine.Workers.StageWorker
  alias Lagrange.Platform.TestRepo, as: Repo
  alias Lagrange.Engine.Test.Generators

  import Ecto.Query, only: [from: 2]

  @holders ["node-a/1", "node-b/2"]

  # The test config's lease window is 300 ms, sized for the runner tests that
  # wait for a lease to run out. Here only `lapse/1` ends a lease: a window
  # that passes between two steps on a loaded machine would end one too, and
  # the model, which knows only the operations, would disagree with the row.
  setup do
    runner = Application.get_env(:lagrange_engine, Lagrange.Engine.StageRunner, [])

    with_config(:lagrange_engine, %{
      Lagrange.Engine.StageRunner => Keyword.put(runner, :lease_ms, :timer.hours(1))
    })
  end

  @tag subject: "Lagrange.Engine.StageLease/most-one-holder-has-live"
  property "at most one holder has a live lease, whatever the interleaving" do
    check all(
            ops <-
              StreamData.list_of(
                StreamData.tuple(
                  {StreamData.member_of(@holders),
                   StreamData.member_of([:take, :renew, :release, :lapse])}
                ),
                min_length: 1,
                max_length: 12
              ),
            max_runs: 25
          ) do
      run = running_run()

      Enum.reduce(ops, nil, fn {holder, op}, live ->
        before = lease(run)
        answer = apply_op(run, holder, op)
        now = lease(run)

        expected = model(op, holder, live, before)
        assert now.holder == expected, "#{op} by #{holder} left #{inspect(now)}"

        case op do
          :take ->
            assert answer == free?(before), "take by #{holder} answered #{answer}"

          :renew ->
            assert answer == (before.holder == holder)

            if before.holder != holder,
              do: assert(now == before, "a renewal by #{holder} changed #{inspect(before)}")

          _ ->
            :ok
        end

        live_holders = Enum.count(@holders, &(now.holder == &1 and live?(now)))
        assert live_holders <= 1

        now.holder
      end)
    end
  end

  @tag subject: "Lagrange.Engine.StageLease/take-refuses-while-another-holder"
  test "a take refuses while another holder's lease is live, and takes a lapsed one" do
    run = running_run()

    assert :ok = StageLease.take(run.id, "node-a/1")
    assert {:error, :held} = StageLease.take(run.id, "node-b/2")
    assert lease(run).holder == "node-a/1"

    lapse(run)
    assert :ok = StageLease.take(run.id, "node-b/2")
    assert lease(run).holder == "node-b/2"
  end

  @tag subject: "Lagrange.Engine.StageLease/ending-clears-lease"
  test "an ending clears the lease" do
    run = running_run()
    :ok = StageLease.take(run.id, "node-a/1")

    {:ok, _} = Engine.strand_run(run, authorize?: false)

    assert lease(run) == %{holder: nil, expires_at: nil}
  end

  describe "a lapsed lease is settled from the run's record" do
    @tag subject: "Lagrange.Engine.StageLease/resumes-left-counts-one-frees"
    test "with resumes left it counts one, frees the lease and enqueues the stage again" do
      run = running_run()
      stage = open_stage(run)
      :ok = StageLease.take(run.id, "node-a/1")
      lapse(run)

      assert {:ok, settled} = settle(run)
      assert settled.stage_resumes == 1
      assert lease(run) == %{holder: nil, expires_at: nil}

      assert [%{args: args}] = start_jobs(run)
      assert args["attempt"] == stage.attempt and args["generation"] == "l1"
      assert args["input"] == stage.input
    end

    @tag subject: "Lagrange.Engine.StageLease/allowance-spent-strands-run"
    test "with the allowance spent it strands the run" do
      run = running_run()
      open_stage(run)
      spend_resumes(run, SettleLapsedStage.resume_allowance())
      :ok = StageLease.take(run.id, "node-a/1")
      lapse(run)

      assert {:ok, _} = settle(run)

      ended = Ash.get!(Run, run.id, authorize?: false)
      assert ended.state == :failed and ended.terminal_cause == :stranded
      assert start_jobs(run) == []
    end

    @tag subject: "Lagrange.Engine.StageLease/lease-renewed-after-sweep-s"
    test "a lease renewed after the sweep's read is not settled" do
      run = running_run()
      open_stage(run)
      :ok = StageLease.take(run.id, "node-a/1")
      lapse(run)
      [read] = lapsed_runs(run)
      assert StageLease.renew(run.id, "node-a/1")

      assert {:error, _} =
               read
               |> Ash.Changeset.for_update(:settle_lapsed_stage, %{}, authorize?: false)
               |> Ash.update()

      assert lease(run).holder == "node-a/1"
      assert Ash.get!(Run, run.id, authorize?: false).stage_resumes == 0
    end
  end

  describe "a lapsed lease starts only a stage that has not finished" do
    @tag subject: "Lagrange.Engine.StageLease/finished-stage-not-run-again"
    test "a finished stage is not run again while its next job waits" do
      run = running_run()
      finished = open_stage(run)
      Engine.finish_stage!(finished, :ok, %{output: %{"plan" => "done"}}, authorize?: false)

      {:ok, waiting} =
        StageWorker.enqueue(run, :shout, %{"objective" => "again"}, attempt: 2)

      :ok = StageLease.take(run.id, "node-a/1")
      lapse(run)

      assert {:ok, _settled} = settle(run)
      assert lease(run) == %{holder: nil, expires_at: nil}
      assert [%{id: id}] = start_jobs(run)
      assert id == waiting.id
    end

    @tag subject: "Lagrange.Engine.StageLease/finished-stage-nothing-waiting-starts"
    test "a finished stage with nothing waiting starts nothing" do
      run = running_run()
      finished = open_stage(run)
      Engine.finish_stage!(finished, :ok, %{output: %{"plan" => "done"}}, authorize?: false)
      :ok = StageLease.take(run.id, "node-a/1")
      lapse(run)

      assert {:ok, _settled} = settle(run)
      assert start_jobs(run) == []
    end

    @tag subject: "Lagrange.Engine.StageLease/handoff-whose-job-was-lost"
    test "a handoff whose job was lost is started on the handoff's input" do
      run = running_run()

      predecessor =
        Engine.begin_stage!(%{run_id: run.id, role: :say, attempt: 1, input: %{}},
          authorize?: false
        )

      handed = %{"objective" => "plan the settings screen"}

      {:ok, _event} =
        Engine.emit_run_event(
          %{
            run_id: run.id,
            kind: :handoff,
            stage_id: predecessor.id,
            payload: %{from: :say, to: :shout, attempt: 1, input: handed}
          },
          authorize?: false
        )

      :ok = StageLease.take(run.id, "node-a/1")
      lapse(run)

      assert {:ok, _settled} = settle(run)
      assert [%{args: args}] = start_jobs(run)
      assert args["role"] == "shout" and args["attempt"] == 1
      assert args["input"] == handed
    end
  end

  # --- the model --------------------------------------------------------------

  # The holder the row should name after `op`.
  defp model(:take, holder, _live, before),
    do: if(free?(before), do: holder, else: before.holder)

  defp model(:renew, _holder, _live, before), do: before.holder

  defp model(:release, holder, _live, before),
    do: if(before.holder == holder, do: nil, else: before.holder)

  defp model(:lapse, _holder, _live, before), do: before.holder

  defp free?(%{holder: nil}), do: true
  defp free?(lease), do: not live?(lease)

  defp live?(%{expires_at: nil}), do: false
  defp live?(%{expires_at: at}), do: DateTime.compare(at, DateTime.utc_now()) == :gt

  # --- the operations -----------------------------------------------------------

  defp apply_op(run, holder, :take), do: StageLease.take(run.id, holder) == :ok
  defp apply_op(run, holder, :renew), do: StageLease.renew(run.id, holder)
  defp apply_op(run, holder, :release), do: StageLease.release(run.id, holder)

  defp apply_op(run, _holder, :lapse), do: lapse(run)

  # Moves the expiry into the past in SQL: no action ages a lease, which is
  # the point of the column.
  defp lapse(run) do
    past = DateTime.add(DateTime.utc_now(), -1, :second)

    Repo.update_all(
      from(r in "engine_runs",
        where: r.id == type(^run.id, :binary_id) and not is_nil(r.stage_lease_holder)
      ),
      set: [stage_lease_expires_at: past]
    )

    :ok
  end

  @tag scenario: "engine/FR-549/S1"
  test "a renew the action refuses names the action and the cause" do
    run = running_run()

    error =
      assert_raise Ash.Error.Invalid, fn ->
        StageLease.renew_all([run.id, "not-a-uuid"], "node-a/1")
      end

    message = Exception.message(error)

    assert message =~ "Lagrange.Engine.Run.renew_stage_lease"
    assert message =~ "not-a-uuid"
    refute message =~ "no errors were produced"
  end

  defp lease(run) do
    fresh = Ash.get!(Run, run.id, authorize?: false)
    %{holder: fresh.stage_lease_holder, expires_at: fresh.stage_lease_expires_at}
  end

  defp running_run do
    tenant = Generators.Tenancy.active_tenant()
    scope = scope_for(tenant.id)
    project = Generators.project(owner_ref: tenant.id, name: "lease-#{uid()}")
    thread = Engine.open_thread!(tenant.id, project.id, %{title: "t-#{uid()}"}, scope: scope)

    %{
      tenant_id: tenant.id,
      thread_id: thread.id,
      project_id: project.id,
      starting_stage: :shout,
      instruction: "a settings screen",
      scope_snapshot: %{"tenant_id" => tenant.id}
    }
    |> Engine.admit_run!(scope: scope)
    |> Engine.start_run!(%{current_stage: :shout}, scope: scope)
  end

  defp open_stage(run) do
    Engine.begin_stage!(
      %{run_id: run.id, role: :shout, attempt: 1, input: %{"objective" => "plan"}},
      authorize?: false
    )
  end

  defp lapsed_runs(run) do
    Run
    |> Ash.Query.for_read(:lapsed_stages, %{}, authorize?: false)
    |> Ash.Query.filter(id == ^run.id)
    |> Ash.read!()
  end

  defp settle(run) do
    [read] = lapsed_runs(run)

    read
    |> Ash.Changeset.for_update(:settle_lapsed_stage, %{}, authorize?: false)
    |> Ash.update()
  end

  defp spend_resumes(run, n) do
    Repo.update_all(
      from(r in "engine_runs", where: r.id == type(^run.id, :binary_id)),
      set: [stage_resumes: n]
    )
  end

  defp uid, do: System.unique_integer([:positive])
end
