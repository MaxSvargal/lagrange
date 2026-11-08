defmodule Lagrange.Product.Upgrade.RunInternalsTest do
  @moduledoc """
  `engine/FR-574`: the upgrader moves a product's references to the runner,
  the stage worker and admission onto `Flow` and `Port.AgentRuns`, and names
  each site.
  """
  # Sync: node_global -- Igniter's project build disturbs the shared Mix and code state the async suites read.
  use ExUnit.Case, async: false

  import Igniter.Test, only: [test_project: 1]

  @stages """
  defmodule Test.RunInternals.Stages do
    alias Lagrange.Engine.Admission
    alias Lagrange.Engine.Flow.Runner
    alias Lagrange.Engine.Workers.StageWorker

    def method_worker, do: Lagrange.Engine.Workers.StageWorker
    def start(scope), do: Runner.start(__MODULE__, %{}, scope: scope)
    def queue(run), do: StageWorker.enqueue(run, :planner, %{})
    def queue(run, role), do: StageWorker.enqueue(run, role)
    def worker_name, do: inspect(StageWorker)
    def own_worker, do: __MODULE__.StageWorker
    def drain(jobs), do: Enum.each(jobs, &Runner.perform(%{&1 | args: Map.delete(&1.args, "due_at")}))
    def hold(run, opts), do: Admission.occupy(run, opts)
    def claim(run, opts), do: Admission.claim(run, opts)
    def slots(tenant_id, opts), do: Admission.open(tenant_id, opts)
  end
  """

  @release """
  defmodule Test.RunInternals.Release do
    alias Lagrange.Engine.Admission

    def release(run), do: Admission.release(run)
  end
  """

  defp upgrade(files) do
    [files: files]
    |> test_project()
    |> Igniter.compose_task("lagrange_kernel.upgrade", ["old", "new"])
  end

  defp content(igniter, path),
    do: igniter.rewrite |> Rewrite.source!(path) |> Rewrite.Source.get(:content)

  defp notices(igniter, path),
    do: igniter.notices |> Enum.reverse() |> Enum.filter(&String.starts_with?(&1, path <> ":"))

  @tag subject: "Mix.Tasks.LagrangeKernel.Upgrade/moves-the-run-internals"
  test "the runner, stage worker and admission references move to Flow and Port.AgentRuns" do
    igniter = upgrade(%{"lib/test/stages.ex" => @stages})
    content = content(igniter, "lib/test/stages.ex")

    assert content =~ "def method_worker, do: Lagrange.Engine.Port.AgentRuns.stage_worker()"
    assert content =~ "Lagrange.Engine.Flow.start(__MODULE__, %{}, scope: scope)"
    assert content =~ "Lagrange.Engine.Port.AgentRuns.enqueue_stage(run, :planner, %{})"
    assert content =~ "Lagrange.Engine.Port.AgentRuns.enqueue_stage(run, role)"
    assert content =~ "inspect(Lagrange.Engine.Port.AgentRuns.stage_worker())"
    assert content =~ "&Lagrange.Engine.Flow.worker().perform("
    assert content =~ "Lagrange.Engine.Port.AgentRuns.occupy_slot(run, opts)"
    assert content =~ "Lagrange.Engine.Port.AgentRuns.claim_slot(run, opts)"
    assert content =~ "Lagrange.Engine.Port.AgentRuns.slots(tenant_id, opts)"
    assert content =~ "def own_worker, do: __MODULE__.StageWorker"

    for internal <- ["Runner", "Workers.StageWorker", "Admission"],
        do: refute(content =~ internal)

    assert length(notices(igniter, "lib/test/stages.ex")) == 9

    ExUnit.CaptureIO.capture_io(:stderr, fn ->
      assert [{Test.RunInternals.Stages, _binary}] = Code.compile_string(content)
    end)

    :code.purge(Test.RunInternals.Stages)
    :code.delete(Test.RunInternals.Stages)
  end

  @tag subject: "Mix.Tasks.LagrangeKernel.Upgrade/names-an-admission-call-left"
  test "an admission call with no public home keeps its alias and is named" do
    igniter = upgrade(%{"lib/test/release.ex" => @release})
    content = content(igniter, "lib/test/release.ex")

    assert content =~ "alias Lagrange.Engine.Admission"
    assert content =~ "Admission.release(run)"
    assert [notice] = notices(igniter, "lib/test/release.ex")
    assert notice =~ ~r/\Alib\/test\/release\.ex:4 names Lagrange\.Engine\.Admission/
  end
end
