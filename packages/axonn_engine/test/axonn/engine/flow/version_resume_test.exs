defmodule Axonn.Engine.Flow.VersionResumeTest do
  @moduledoc "`agents/FR-543`: a run goes on under its flow's next version, or ends visibly."
  # Sync: swaps the registry the stages queue reads and binds a global telemetry handler.
  use Axonn.Engine.Test.DataCase, async: false

  alias Axonn.Engine.Test
  alias Axonn.Engine.Test.Flows.Versions

  @moduletag given: [:tenant, scope: :platform_admin]
  setup do
    test = self()
    id = {__MODULE__, make_ref()}

    :telemetry.attach(
      id,
      [:axonn, :test, :flow_body],
      fn _event, _measure, meta, _ -> send(test, {:hit, meta.step}) end,
      nil
    )

    on_exit(fn ->
      :telemetry.detach(id)
      Test.until(nil)
    end)

    :ok
  end

  defp hits do
    receive do
      {:hit, step} -> [step | hits()]
    after
      0 -> []
    end
  end

  defp deploy(flow) do
    registry = Axonn.Engine.Config.pipelines()
    name = Axonn.Engine.Pipeline.Info.pipeline_name(flow)
    module = Module.concat(__MODULE__, "Registry#{System.unique_integer([:positive])}")

    pipelines =
      Enum.map(registry.declared(), fn declared ->
        if Axonn.Engine.Pipeline.Info.pipeline_name(declared) == name, do: flow, else: declared
      end)

    Module.create(
      module,
      quote do
        use Axonn.Engine.Registry,
          default: unquote(registry.configured()),
          pipelines: unquote(pipelines),
          retired: unquote(registry.retired_pipelines())
      end,
      Macro.Env.location(__ENV__)
    )

    AxonnTestKit.Config.with_config(:axonn_engine, [
      {Axonn.Engine, Keyword.put(Axonn.Engine.Config.all(), :pipelines, module)}
    ])
  end

  defp parked_at_enrich(scope) do
    waiting = Test.run(Versions.V1, %{}, scope: scope)
    Test.until(:enrich)
    parked = Test.signal(waiting, :reviewed, %{})
    Test.until(nil)
    assert parked.stop == {:until, :enrich}
    parked
  end

  @tag subject: "agents/FR-543/S1"
  test "a renamed step resumes, and the step before it is not run again", %{scope: scope} do
    waiting = Test.run(Versions.V1, %{}, scope: scope)
    assert waiting.run.state == :waiting
    assert hits() == [:draft]

    deploy(Versions.Renamed)
    done = Test.signal(waiting, :reviewed, %{})

    assert done.run.state == :completed
    assert hits() == [:enrich, :publish]
    assert Enum.frequencies_by(done.stages, & &1.role) ==
             %{draft: 1, review: 1, enrich: 1, publish: 1}
  end

  @tag subject: "agents/FR-543/S2"
  test "a job naming a retired step resumes at the step its retire names", %{scope: scope} do
    parked = parked_at_enrich(scope)
    assert hits() == [:draft]

    deploy(Versions.Retired)
    done = Test.resume(parked)

    assert done.run.state == :completed
    assert hits() == [:publish]
  end

  @tag subject: "agents/FR-543/S3"
  test "a job naming a step no declaration resolves fails its run with :flow_changed",
       %{scope: scope} do
    parked = parked_at_enrich(scope)

    deploy(Versions.Dropped)
    ended = Test.resume(parked)

    assert ended.run.state == :failed
    assert ended.run.terminal_cause == :flow_changed
    assert [terminal] = for(%{kind: :terminal} = e <- ended.events, do: e.payload)
    detail = Map.get(terminal, "detail", Map.get(terminal, :detail))
    assert detail == %{"flow" => "flow_versions", "step" => "enrich"}
    assert hits() == [:draft]
  end
end
