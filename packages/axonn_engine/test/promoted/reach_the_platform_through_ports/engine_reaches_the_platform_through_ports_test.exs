if !Code.ensure_loaded?(Ops.DomainGraph) do
  Code.require_file(Path.expand("../../../../../ops/lib/domain_graph.ex", __DIR__))
end

defmodule Axonn.Promoted.ReachThePlatformThroughPorts.EngineReachesThePlatformThroughPortsTest do
  @moduledoc """
  Promoted out of the archived change reach-the-platform-through-ports.

  `agents/FR-442/S1` -- the engine names no platform context and no `Axonn.Platform.TestRepo`.
  `agents/FR-442/S2` -- each of the four ports has a configured implementation.
  """
  use ExUnit.Case, async: true

  @ports [
    store: Axonn.Engine.Store,
    workspace: Axonn.Engine.Workspace,
    tenants: Axonn.Engine.Tenants,
    meter: Axonn.Engine.Meter
  ]

  @tag subject: "Axonn.Engine.Workspace/each-port-names-module-implementing"
  test "each port names a module implementing it" do
    config = Application.fetch_env!(:axonn_engine, Axonn.Engine)

    for {key, port} <- @ports do
      impl = Keyword.fetch!(config, key)

      behaviours =
        impl.module_info(:attributes) |> Keyword.get_values(:behaviour) |> List.flatten()

      assert port in behaviours, "#{inspect(impl)} does not implement #{inspect(port)}"
    end
  end
end
