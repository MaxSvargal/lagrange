defmodule Axonn.Engine.Models.FakeConformanceTest do
  @moduledoc """
  The models fake and the ModelAccess adapter answer the same contract, in
  the same run (`agents/FR-441`).
  """
  use ExUnit.Case, async: true
  use Axonn.Ports.Conformance, port: :models, adapter: Axonn.Engine.Models.Fake

  use Axonn.Ports.Conformance,
    port: :models,
    adapter: Axonn.ModelAccess.EngineModels,
    tier: :every_push

  # guards: agents/FR-441 -- the models fake passes the contract the real adapter does

  for adapter <- [Axonn.Engine.Models.Fake, Axonn.ModelAccess.EngineModels] do
    describe inspect(adapter) do
      @adapter adapter

      @tag subject: "Axonn.Engine.Models/declares-models-behaviour"
      test "declares the models behaviour" do
        behaviours = Keyword.get_values(@adapter.module_info(:attributes), :behaviour)
        assert Axonn.Engine.Models in List.flatten(behaviours)
      end

      @tag subject: "agents-runs/models-fake-conformance/reads-tier-either-form-ranks"
      test "reads a tier from either form and ranks every tier apart" do
        tiers = @adapter.tiers()
        assert Enum.any?(tiers) and Enum.all?(tiers, &is_atom/1)

        for tier <- tiers do
          assert @adapter.tier(tier) == tier
          assert @adapter.tier(Atom.to_string(tier)) == tier
        end

        assert @adapter.tier("no-such-tier") == nil
        ranks = Enum.map(tiers, &@adapter.tier_rank/1)
        assert Enum.all?(ranks, &is_integer/1) and Enum.uniq(ranks) == ranks
      end

      @tag subject: "agents-runs/models-fake-conformance/ranks-every-effort-no-unknown"
      test "ranks every effort and no unknown one" do
        efforts = @adapter.efforts()
        assert Enum.any?(efforts) and Enum.all?(efforts, &is_binary/1)
        assert Enum.all?(efforts, &is_integer(@adapter.effort_rank(&1)))
        assert @adapter.effort_rank(nil) == nil
      end

      @tag subject: "agents-runs/models-fake-conformance/bounds-role-s-stage-above"
      test "bounds a role's stage above its silence deadline" do
        assert %{silence_ms: silence, ceiling_ms: nil} = @adapter.bounds(nil)
        assert silence > 0
        assert [role | _] = Axonn.Engine.Role.written()
        assert %{silence_ms: ^silence, ceiling_ms: ceiling} = @adapter.bounds(role)
        assert ceiling > silence
      end

      @tag subject: "agents-runs/models-fake-conformance/refuses-model-catalogue-does-not"
      test "refuses a model the catalogue does not hold" do
        assert {:error, :unknown_model} = @adapter.check("no-such-model", :anthropic)
      end

      @tag subject: "agents-runs/models-fake-conformance/lists-built-tools-image-shapes"
      test "lists built-in tools and image shapes" do
        assert Enum.all?(@adapter.builtin_tools(), &is_binary/1)
        assert Enum.all?(@adapter.image_sizes(), &is_atom/1)
        assert Enum.all?(@adapter.image_aspects(), &is_binary/1)
      end
    end
  end
end
