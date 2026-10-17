defmodule Axonn.Engine.RoleOptionsTest do
  use ExUnit.Case, async: true

  alias Axonn.Engine.RoleOptions

  @ceiling Path.expand("../../../../../ops/baselines/role_options.ceiling", __DIR__)

  @tag scenario: "agents/FR-472/S4"
  test "the list holds exactly the number its ceiling records" do
    ceiling = @ceiling |> File.read!() |> String.trim() |> String.to_integer()

    assert RoleOptions.within_ceiling(ceiling) == :ok
  end
end
