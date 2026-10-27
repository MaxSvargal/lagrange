defmodule Lagrange.ModelAccess.CatalogTest do
  @moduledoc """
  The model catalog's checks (`model-access/FR-028`): each refusal reason a
  tier binding can meet, and the env each provider launches with
  (`model-access/FR-027`).
  """
  use ExUnit.Case, async: true

  alias Lagrange.ModelAccess.Catalog
  alias Lagrange.ModelAccess.Providers

  @all_configured [configured?: &__MODULE__.yes/1]

  def yes(_provider), do: true
  def no(_provider), do: false

  describe "model-access/FR-028 check/3" do
    @tag subject: "Lagrange.ModelAccess.Catalog/model-binds-provider-carries"
    test "every model binds on every provider that carries it" do
      for {model, %{providers: providers}} <- Catalog.models(), {provider, _id} <- providers do
        assert Catalog.check(model, provider, @all_configured) == :ok
      end
    end

    @tag subject: "Lagrange.ModelAccess.Catalog/shipped-model-carried-bedrock-vertex"
    test "every shipped model is carried on bedrock and vertex as well as anthropic" do
      for {model, _entry} <- Catalog.models(), provider <- Catalog.providers() do
        assert Catalog.check(model, provider, @all_configured) == :ok,
               "#{model} on #{provider}"
      end
    end

    @tag subject: "Lagrange.ModelAccess.Catalog/model-catalog-hold-refused-unknown"
    test "a model the catalog does not hold is refused as unknown" do
      assert Catalog.check("claude-sonnet-9", :anthropic, @all_configured) ==
               {:error, :unknown_model}
    end

    @tag subject: "Lagrange.ModelAccess.Catalog/provider-carry-model-refused"
    test "a provider that does not carry the model is refused" do
      models = %{
        "claude-x-1" => %{providers: %{anthropic: "claude-x-1"}, efforts: [], tools?: true}
      }

      assert Catalog.check("claude-x-1", :bedrock, [models: models] ++ @all_configured) ==
               {:error, :provider_does_not_carry}
    end

    @tag subject: "Lagrange.ModelAccess.Catalog/model-without-tool-use-refused"
    test "a model without tool use is refused" do
      models = %{
        "claude-x-1" => %{providers: %{anthropic: "claude-x-1"}, efforts: [], tools?: false}
      }

      assert Catalog.check("claude-x-1", :anthropic, [models: models] ++ @all_configured) ==
               {:error, :no_tools}
    end

    @tag subject: "Lagrange.ModelAccess.Catalog/provider-without-platform-credentials-refused"
    test "a provider without the platform's credentials is refused" do
      assert Catalog.check("claude-opus-5-5", :bedrock, configured?: &__MODULE__.no/1) ==
               {:error, :provider_not_configured}
    end
  end

  describe "orders" do
    @tag subject: "Lagrange.ModelAccess.Catalog/tiers-efforts-rank-lowest-first"
    test "tiers and efforts rank lowest first" do
      assert Enum.map(Catalog.tiers(), &Catalog.tier_rank/1) == [0, 1, 2]
      assert Catalog.effort_rank("low") < Catalog.effort_rank("max")
      assert Catalog.effort_rank("bogus") == nil
    end
  end

  describe "model-access/FR-027 Providers" do
    @tag subject: "Lagrange.ModelAccess.Catalog/anthropic-adds-nothing"
    test "anthropic adds nothing" do
      assert Providers.env(:anthropic, fn _ -> "x" end) == []
      assert Providers.configured?(:anthropic, fn _ -> nil end)
    end

    @tag subject: "Lagrange.ModelAccess.Catalog/bedrock-needs-region-credential-launches"
    test "bedrock needs a region and a credential, and launches with them" do
      env = %{"AWS_REGION" => "eu-west-1", "AWS_BEARER_TOKEN_BEDROCK" => "t"}
      getenv = &Map.get(env, &1)

      assert Providers.configured?(:bedrock, getenv)
      refute Providers.configured?(:bedrock, &Map.get(%{"AWS_REGION" => "eu-west-1"}, &1))

      assert {"CLAUDE_CODE_USE_BEDROCK", "1"} in Providers.env(:bedrock, getenv)
      assert {"AWS_REGION", "eu-west-1"} in Providers.env(:bedrock, getenv)
    end

    @tag subject: "Lagrange.ModelAccess.Catalog/vertex-needs-project-region-launches"
    test "vertex needs a project and a region, and launches with them" do
      env = %{"ANTHROPIC_VERTEX_PROJECT_ID" => "p", "CLOUD_ML_REGION" => "us-east5"}
      getenv = &Map.get(env, &1)

      assert Providers.configured?(:vertex, getenv)
      refute Providers.configured?(:vertex, fn _ -> "" end)

      assert Providers.env(:vertex, getenv) == [
               {"CLAUDE_CODE_USE_VERTEX", "1"},
               {"ANTHROPIC_VERTEX_PROJECT_ID", "p"},
               {"CLOUD_ML_REGION", "us-east5"}
             ]
    end
  end
end
