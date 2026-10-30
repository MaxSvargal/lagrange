defmodule Lagrange.Engine.Promoted.LetTheKitDriveStages.Support do
  @moduledoc """
  Promoted out of the archived change let-the-kit-drive-stages.

  Slot holders and timing the `testing/FR-067` and `FR-068` graders share.
  """

  import ExUnit.Assertions

  alias Lagrange.Engine.StageRunner

  @doc "Fills `run`'s pipeline stage slots from a process outside the test, each held `ms`."
  def hold_all(run, ms), do: hold(run, ms, :infinity)

  @doc "Holds `count` of `run`'s pipeline stage slots from a process outside the test for `ms`."
  def hold(run, ms, count) do
    parent = self()
    spawn(fn -> send(parent, {:held, fill(run, ms, count, [])}) end)
    assert_receive {:held, pids}, 1_000
    assert pids != []
    pids
  end

  defp fill(_run, _ms, 0, held), do: held

  defp fill(run, ms, count, held) do
    case StageRunner.start_stage(StageRunner, run.pipeline, fn -> receive(after: (ms -> :ok)) end) do
      {:ok, pid} ->
        fill(run, ms, if(count == :infinity, do: count, else: count - 1), [pid | held])

      {:wait, :at_capacity} ->
        held
    end
  end

  @doc "`fun`'s result, or the exception it raised, and the wall milliseconds it took."
  def timed(fun) do
    started = System.monotonic_time(:millisecond)

    result =
      try do
        fun.()
      rescue
        exception -> exception
      end

    {System.monotonic_time(:millisecond) - started, result}
  end
end

defmodule Lagrange.Engine.Promoted.LetTheKitDriveStages.KitSettlesStagesTest do
  @moduledoc """
  Promoted out of the archived change let-the-kit-drive-stages.

  `testing/FR-067`: a test settles stage work through the kit, which waits
  through the shared stage cap on its own run only. Serial: the scenarios
  fill the node's stage cap.
  """
  # Sync: app_env -- the scenarios fill the node-wide stage cap
  use Lagrange.Engine.Test.Case, async: false

  import Lagrange.Engine.Promoted.LetTheKitDriveStages.Support

  alias Lagrange.Engine.Test.EchoPipeline
  alias Lagrange.Engine.Test.Report

  @moduletag :capture_log

  describe "a full cap" do
    @describetag scenario: "testing/FR-067/S1"

    test "does not change the outcome", %{scope: scope} do
      :ok = within(15_000)
      admitted = admit(EchoPipeline, "say it", scope: scope, from: :say)
      held = hold_all(admitted.run, 2_000)

      {ms, report} = timed(fn -> settle(admitted.run, scope) end)

      assert %Report{stop: :ended} = report
      assert Enum.count(report.stages, &(&1.role == :say)) == 1
      refute Enum.any?(held, &Process.alive?/1)
      assert ms < 12_000
    end
  end

  describe "another test's stage" do
    @describetag scenario: "testing/FR-067/S2"

    test "does not hold the settle", %{scope: scope} do
      :ok = within(15_000)
      admitted = admit(EchoPipeline, "say it", scope: scope, from: :say)
      [other] = hold(admitted.run, 10_000, 1)
      on_exit(fn -> Process.exit(other, :kill) end)

      {ms, report} = timed(fn -> settle(admitted.run, scope) end)

      assert %Report{stop: :ended} = report
      assert Enum.count(report.stages, &(&1.role == :say)) == 1
      assert Process.alive?(other)
      assert ms < 5_000
    end
  end
end

defmodule Lagrange.Engine.Promoted.LetTheKitDriveStages.LeftRunningTest do
  @moduledoc """
  Promoted out of the archived change let-the-kit-drive-stages.

  `testing/FR-068/S1`, first half: a test leaves two stages running. ExUnit
  runs async modules before serial ones, so `NextTestTest` starts after it.
  """
  use Lagrange.Engine.Test.DataCase, async: true

  alias Lagrange.Engine.StageRunner

  @moduletag scenario: "testing/FR-068/S1"
  @moduletag subject: "testing/FR-068/S1/first-half"

  test "leaves two stages running" do
    Lagrange.Platform.TestRepo.query!("SELECT 1")

    left =
      for _slot <- 1..2 do
        assert {:ok, pid} = start_when_free(fn -> receive(after: (60_000 -> :ok)) end)
        pid
      end

    :persistent_term.put({Lagrange.Engine.Promoted.LetTheKitDriveStages, :left}, left)
  end

  defp start_when_free(fun) do
    with {:error, :at_capacity} <- StageRunner.start(fun) do
      for pid <- Enum.take(Task.Supervisor.children(Lagrange.Engine.StageSupervisor), 1) do
        ref = Process.monitor(pid)
        assert_receive {:DOWN, ^ref, :process, _, _}, 30_000
      end

      start_when_free(fun)
    end
  end
end

defmodule Lagrange.Engine.Promoted.LetTheKitDriveStages.NextTestTest do
  @moduledoc """
  Promoted out of the archived change let-the-kit-drive-stages.

  `testing/FR-068/S1`, second half: the next test finds the slots free.
  """
  # Sync: app_env -- runs after the async first half, which ExUnit runs first
  use Lagrange.Engine.Test.DataCase, async: false

  alias Lagrange.Engine.StageRunner

  @moduletag scenario: "testing/FR-068/S1"

  test "finds both slots free and no stage of the ended test alive" do
    Lagrange.Platform.TestRepo.query!("SELECT 1")
    left = :persistent_term.get({Lagrange.Engine.Promoted.LetTheKitDriveStages, :left}, [])
    :persistent_term.erase({Lagrange.Engine.Promoted.LetTheKitDriveStages, :left})
    assert length(left) == 2
    refute Enum.any?(left, &Process.alive?/1)

    taken =
      for _slot <- 1..2 do
        assert {:ok, pid} = StageRunner.start(fn -> receive(after: (60_000 -> :ok)) end)
        pid
      end

    Enum.each(taken, &Process.exit(&1, :kill))
  end
end
