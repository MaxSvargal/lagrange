if !Code.ensure_loaded?(Ops.DomainGraph) do
  Code.require_file(Path.expand("../../../../../ops/lib/domain_graph.ex", __DIR__))
end

defmodule Axonn.Promoted.RunTheModelThroughAPort.EngineReachesTheModelThroughPortsTest do
  @moduledoc """
  Promoted out of the archived change run-the-model-through-a-port.

  `agents/FR-441/S1` -- the engine names no `Axonn.ModelAccess` module.
  `agents/FR-441/S2` -- the configured adapters implement the two ports.
  `agents/FR-441/S3` -- an invocation runs on the fake harness with no OS process.
  """
  # Sync: swaps the :axonn Axonn.Engine harness config
  use ExUnit.Case, async: false

  import Axonn.TestKit.Config, only: [with_config: 2]

  @tag subject: "Axonn.Engine.Harness/configured-adapters-implement-ports"
  test "the configured adapters implement the ports" do
    config = Axonn.Config.fetch_env!(:axonn_engine, Axonn.Engine)

    for {key, port} <- [harness: Axonn.Engine.Harness, models: Axonn.Engine.Models] do
      impl = Keyword.fetch!(config, key)

      behaviours =
        impl.module_info(:attributes) |> Keyword.get_values(:behaviour) |> List.flatten()

      assert port in behaviours, "#{inspect(impl)} does not implement #{inspect(port)}"
    end
  end

  @tag subject: "Axonn.Engine.Harness/invocation-runs-on-fake-harness"
  test "an invocation runs on the fake harness and starts no OS process" do
    previous = Axonn.Config.fetch_env!(:axonn_engine, Axonn.Engine)

    with_config(:axonn_engine, [
      {Axonn.Engine, Keyword.put(previous, :harness, Axonn.Engine.Harness.Fake)}
    ])

    ports_before = MapSet.new(Port.list())

    {:ok, events} = Axonn.Engine.Harness.start(Axonn.Engine.Harness.Fake.spec())
    events = Enum.to_list(events)

    assert events != []
    assert Enum.all?(events, &is_struct(&1, Axonn.Engine.Harness.Event))
    assert MapSet.new(Port.list()) |> MapSet.difference(ports_before) |> MapSet.size() == 0
  end
end
