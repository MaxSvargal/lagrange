defmodule Lagrange.Promoted.ConfigureAgentsFromTheAdmin.TierBindingTest do
  @moduledoc """
  A tier binding names a model the catalog holds, checked before any version
  is written (`model-access/FR-028/S1`), a binding a later catalog drops
  falls back to the shipped one (`model-access/FR-028/S2`), and a rollback is
  a new, audited version (`admin-console/FR-023/S2`). Driven through the
  domains' code interfaces as an operator granted `configures_agents?`.
  """
  use Lagrange.Platform.DataCase, async: true

  alias Lagrange.Engine.Profiles.Defaults
  alias Lagrange.Engine.Profiles.Loader
  alias Lagrange.Engine.Profiles.Registry
  alias Lagrange.Operators

  setup do
    {:ok, operator} =
      Operators.create_operator("configurer-#{System.unique_integer([:positive])}@example.com",
        authorize?: false
      )

    {:ok, operator} = Operators.grant_agent_configuration(operator, authorize?: false)
    %{operator: operator}
  end

  defp message(%Ash.Error.Invalid{} = error), do: Exception.message(error)

  defp layers(subject, actor),
    do: Lagrange.Engine.profile_layer_history!(subject, actor: actor)

  describe "an unknown model is refused" do
    @tag subject: "Lagrange.ModelAccess/binding-balanced-to-claude-sonnet"
    test "binding balanced to claude-sonnet-9 is refused because the catalog lacks it", %{
      operator: op
    } do
      assert {:error, error} =
               Lagrange.ModelAccess.publish_tier(
                 %{
                   name: :balanced,
                   model: "claude-sonnet-9",
                   provider: :anthropic,
                   note: "newer"
                 },
                 actor: op
               )

      assert message(error) =~ "the catalog holds no model claude-sonnet-9"
      assert Lagrange.ModelAccess.tier_history!(actor: op) == []
    end
  end


  describe "a retired model falls back" do
    @tag subject: "model-access/FR-028/S2"
    test "a fast binding to a model the release dropped resolves to the shipped one", %{
      operator: op
    } do
      # Published under an earlier release's catalog, which held the model.
      Ash.Seed.seed!(Lagrange.ModelAccess.Tier, %{
        name: :fast,
        model: "claude-haiku-3",
        provider: :anthropic,
        version: 1,
        note: "cheap",
        author_id: op.id,
        digest: "d"
      })

      assert Loader.tiers().fast == Defaults.tiers().fast

      assert [%{name: :fast, model: "claude-haiku-3", version: 1, reason: reason}] =
               Loader.stale_tiers()

      assert reason =~ "no model claude-haiku-3"
    end
  end

  describe "a rollback is a new version" do
    @tag subject: "admin-console/FR-023/S2"
    test "rolling a global layer back from 3 to 1 writes version 4 with 1's settings", %{
      operator: op
    } do
      for {turns, n} <- Enum.with_index([30, 50, 70], 1) do
        Lagrange.Engine.publish_profile_layer!(
          %{
            subject: "reader.progress",
            scope_kind: :global,
            settings: %{"max_turns" => turns},
            note: "take #{n}"
          },
          actor: op
        )
      end

      v1 = Enum.find(layers("reader.progress", op), &(&1.version == 1))

      assert {:ok, v4} = Registry.rollback(v1, "70 ran out of budget", actor: op)
      assert {v4.version, v4.settings, v4.rolled_back_from} == {4, %{"max_turns" => 30}, 1}
      assert v4.digest == v1.digest

      assert [current] = Lagrange.Engine.current_profile_layers!(actor: op)
      assert current.id == v4.id

      require Ash.Query

      assert [entry] =
               Lagrange.Operators.AuditEvent
               |> Ash.Query.filter(target_id == ^to_string(v4.id))
               |> Ash.read!(authorize?: false)

      assert {entry.operator_id, entry.action, entry.reason} ==
               {op.id, "publish", "70 ran out of budget"}

      assert entry.metadata["rolled_back_from"] == 1
      assert entry.metadata["version"] == 4
    end
  end
end
