defmodule Lagrange.Engine.NoPipelinesTest do
  @moduledoc "A host that registers no pipeline boots the engine with none (`engine/FR-475`)."
  use ExUnit.Case, async: true

  alias Lagrange.Engine.{Pipelines, StageRunner}
  alias Lagrange.Engine.Roles.Model.Guard

  defmodule TightModels do
    @moduledoc false
    def bounds(_role), do: %{silence_ms: 60_000, ceiling_ms: 1_000}
  end

  defp unset_pipelines do
    LagrangeTestKit.Config.with_config(:lagrange_engine, %{
      Lagrange.Engine => Keyword.delete(Lagrange.Engine.Config.all(), :pipelines)
    })
  end

  defp runner_children do
    name = :"runner_#{System.unique_integer([:positive])}"
    pid = start_supervised!(StageRunner.child_spec(name: name))
    Supervisor.which_children(pid)
  end

  defp ceiling_problems,
    do: for({:stage_ceiling_too_low, _, _, _} = problem <- Guard.problems(), do: problem)

  @tag subject: "Lagrange.Engine.Config.pipelines/0/unset-reads-as-none"
  test "with no pipelines configured the engine supervisor boots and no stage ceiling is checked" do
    unset_pipelines()
    Lagrange.Engine.Binding.bind(:models, TightModels)

    assert Pipelines.names() == []
    assert Pipelines.default() == nil
    assert {:ok, {_flags, [_ | _]}} = Lagrange.Engine.Supervisor.init([])
    assert runner_children() == []
    assert ceiling_problems() == []
    assert Lagrange.Engine.Run.Kind.kinds() == []
    assert Lagrange.Engine.Run.Kind.expression([], %{}) == nil
  end

  @tag subject: "Lagrange.Engine.Config.pipelines/0/configured-registry-checked"
  test "a configured registry starts a supervisor per pipeline and still reports a low ceiling" do
    Lagrange.Engine.Binding.bind(:models, TightModels)

    assert [_ | _] = names = Pipelines.names()
    assert length(runner_children()) == length(names)
    assert [{:stage_ceiling_too_low, _role, 1_000, 60_000} | _] = ceiling_problems()
  end

  @tag subject: "Lagrange.Engine.Roles.Model.Guard.verify_at_boot?/0/defaults-to-pipelines"
  test "with no pipelines and no verify_at_boot? set, boot skips the backend check" do
    LagrangeTestKit.Config.with_config(:lagrange_engine, %{
      Lagrange.Engine.Roles.Model => []
    })

    assert Guard.verify_at_boot?()

    unset_pipelines()

    refute Guard.verify_at_boot?()
    assert Guard.verify_at_boot!() == :skipped
  end

  @tag capture_log: true
  @tag subject: "Lagrange.Engine.StageRunner.config/1/defaults"
  test "with no StageRunner config the runner and the lease keeper read their defaults" do
    unset_pipelines()
    LagrangeTestKit.Config.with_config(:lagrange_engine, %{Lagrange.Engine.StageRunner => []})

    assert StageRunner.config(:concurrency) == 4
    assert StageRunner.config(:renew_ms) == 30_000
    assert StageRunner.config(:await_ms) == 0

    keeper =
      start_supervised!(
        {Lagrange.Engine.StageLeases, registry: StageRunner.registry(), name: nil},
        restart: :temporary
      )

    assert Process.alive?(keeper)
  end

  @tag subject: "Lagrange.Engine.Registry.build!/3/default-required-with-pipelines"
  test "a registry with pipelines still needs a default among them" do
    [pipeline | _] = Pipelines.declared()

    assert_raise ArgumentError, ~r/which :pipelines does not list/, fn ->
      Lagrange.Engine.Registry.build!(nil, [pipeline], [])
    end
  end
end
