defmodule Axonn.Promoted.ConfigureAgentsFromTheAdmin.TierBindingTest do
  @moduledoc """
  A tier binding names a model the catalog holds, checked before any version
  is written (`model-access/FR-028/S1`). Driven through `Axonn.ModelAccess` as
  an operator granted `configures_agents?`.
  """
  use Axonn.Platform.DataCase, async: true

  alias Axonn.Operators

  setup do
    {:ok, operator} =
      Operators.create_operator("configurer-#{System.unique_integer([:positive])}@example.com",
        authorize?: false
      )

    {:ok, operator} = Operators.grant_agent_configuration(operator, authorize?: false)
    %{operator: operator}
  end

  defp message(%Ash.Error.Invalid{} = error), do: Exception.message(error)

  describe "an unknown model is refused" do
    @tag subject: "Axonn.ModelAccess/binding-balanced-to-claude-sonnet"
    test "binding balanced to claude-sonnet-9 is refused because the catalog lacks it", %{
      operator: op
    } do
      assert {:error, error} =
               Axonn.ModelAccess.publish_tier(
                 %{
                   name: :balanced,
                   model: "claude-sonnet-9",
                   provider: :anthropic,
                   note: "newer"
                 },
                 actor: op
               )

      assert message(error) =~ "the catalog holds no model claude-sonnet-9"
      assert Axonn.ModelAccess.tier_history!(actor: op) == []
    end
  end
end
