defmodule Lagrange.ModelAccess.Cli.DriverDefaultTest do
  # Sync: node_global -- with_config moves the engine's application environment
  use ExUnit.Case, async: false

  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Engine.Roles.Model
  alias Lagrange.ModelAccess.Cli.Invoke

  @tag subject: "platform/FR-085/S1/model-access-answers-the-delegated-driver"
  test "a host that names no driver launches through the CLI" do
    with_config(:lagrange_engine, [
      {Model,
       Keyword.delete(Lagrange.Config.get_env(:lagrange_engine, Model, []), :delegated_driver)}
    ])

    assert Invoke.driver() == Lagrange.ModelAccess.Cli
  end

  @tag subject: "platform/FR-085/S1/a-named-driver-still-wins"
  test "a host's named driver wins over the default" do
    with_config(:lagrange_engine, [{Model, [delegated_driver: __MODULE__]}])

    assert Invoke.driver() == __MODULE__
  end
end
