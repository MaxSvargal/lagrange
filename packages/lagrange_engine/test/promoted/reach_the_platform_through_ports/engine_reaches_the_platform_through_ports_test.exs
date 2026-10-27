defmodule Lagrange.Promoted.ReachThePlatformThroughPorts.EngineReachesThePlatformThroughPortsTest do
  @moduledoc """
  Promoted out of the archived change reach-the-platform-through-ports.

  `engine/FR-442/S1` -- the engine names no platform context and no `Lagrange.Platform.TestRepo`.
  `engine/FR-442/S2` -- each of the four ports has a configured implementation.
  """
  use ExUnit.Case, async: true

  @ports [
    store: Lagrange.Engine.Store,
    workspace: Lagrange.Engine.Workspace,
    tenants: Lagrange.Engine.Tenants,
    meter: Lagrange.Engine.Meter
  ]

  @tag subject: "Lagrange.Engine.Workspace/each-port-names-module-implementing"
  test "each port names a module implementing it" do
    config = Application.fetch_env!(:lagrange_engine, Lagrange.Engine)

    for {key, port} <- @ports do
      impl = Keyword.fetch!(config, key)

      behaviours =
        impl.module_info(:attributes) |> Keyword.get_values(:behaviour) |> List.flatten()

      assert port in behaviours, "#{inspect(impl)} does not implement #{inspect(port)}"
    end
  end
end
