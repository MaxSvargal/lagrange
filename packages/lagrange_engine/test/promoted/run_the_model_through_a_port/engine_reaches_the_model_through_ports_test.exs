defmodule Lagrange.Promoted.RunTheModelThroughAPort.EngineReachesTheModelThroughPortsTest do
  @moduledoc """
  Promoted out of the archived change run-the-model-through-a-port.

  `engine/FR-441/S1` -- the engine names no `Lagrange.ModelAccess` module.
  `engine/FR-441/S2` -- the configured adapters implement the two ports.
  `engine/FR-441/S3` -- an invocation runs on the fake harness with no OS process.
  """
  use ExUnit.Case, async: true

  import LagrangeTestKit.Config, only: [with_config: 2]

  @tag subject: "Lagrange.Engine.Harness/configured-adapters-implement-ports"
  test "the configured adapters implement the ports" do
    config = Lagrange.Config.fetch_env!(:lagrange_engine, Lagrange.Engine)

    for {key, port} <- [harness: Lagrange.Engine.Harness, models: Lagrange.Engine.Models] do
      impl = Keyword.fetch!(config, key)

      behaviours =
        impl.module_info(:attributes) |> Keyword.get_values(:behaviour) |> List.flatten()

      assert port in behaviours, "#{inspect(impl)} does not implement #{inspect(port)}"
    end
  end

  @tag subject: "Lagrange.Engine.Harness/invocation-runs-on-fake-harness"
  test "an invocation runs on the fake harness and starts no OS process" do
    previous = Lagrange.Config.fetch_env!(:lagrange_engine, Lagrange.Engine)

    with_config(:lagrange_engine, [
      {Lagrange.Engine, Keyword.put(previous, :harness, Lagrange.Engine.Harness.Fake)}
    ])

    ports = Port.list()

    {:ok, events} = Lagrange.Engine.Harness.start(Lagrange.Engine.Harness.Fake.spec())
    events = Enum.to_list(events)

    assert events != []
    assert Enum.all?(events, &is_struct(&1, Lagrange.Engine.Harness.Event))
    opened = Port.list() -- ports
    assert Enum.filter(opened, &(Port.info(&1, :connected) == {:connected, self()})) == []
  end
end
