defmodule Lagrange.ModelAccess.ExampleFieldsTest do
  @moduledoc """
  `verification/FR-017`: the derived input of a tier binding and a plan cap
  draws its model, provider and effort from the models port, so
  `Lagrange.Engine.Models.problems/1` accepts it and the access matrix judges
  the policy, not the catalog.
  """
  # guards: a derived tier or plan cap input draws a model or effort the models port refuses
  use ExUnit.Case, async: true

  alias Lagrange.Engine.Models
  alias Lagrange.Examples.Generated
  alias Lagrange.ModelAccess.{PlanCap, Tier}

  defp problems(resource, input) do
    resource
    |> Ash.Changeset.new()
    |> Ash.Changeset.change_attributes(input)
    |> Models.problems()
  end

  @tag subject: "Lagrange.ModelAccess.Tier/derived-input-binds-an-accepted-model"
  test "a derived tier input binds a model the port accepts on its provider" do
    input = Generated.input(Tier, :publish)

    assert Models.check(input.model, input.provider) == :ok
    assert problems(Tier, input) == []
  end

  @tag subject: "Lagrange.ModelAccess.PlanCap/derived-input-names-a-ranked-effort"
  test "a derived plan cap input names an effort the port ranks" do
    for salt <- 0..9 do
      input = Generated.input(PlanCap, :publish, salt)

      assert input.max_effort in Models.efforts()
      assert problems(PlanCap, input) == []
    end
  end
end
