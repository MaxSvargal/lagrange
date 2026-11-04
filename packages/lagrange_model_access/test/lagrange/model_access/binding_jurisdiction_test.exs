defmodule Lagrange.ModelAccess.BindingJurisdictionTest do
  @moduledoc """
  `model-access/FR-063`: a binding's jurisdiction follows from its
  provider and the deployment's region, and a region the map lacks stops
  the boot naming it.
  """
  # Sync: app_env -- the doctor reads the node's application env.
  use ExUnit.Case, async: false

  alias Lagrange.ModelAccess.Providers
  alias Lagrange.Platform.Application, as: Platform

  @check "Lagrange.ModelAccess.Extension.region_map"
  @bedrock %{"AWS_REGION" => "eu-central-1", "AWS_BEARER_TOKEN_BEDROCK" => "t"}

  defp result, do: Enum.find(Platform.diagnose(), &(&1.check == @check))

  describe "model-access/FR-063/S1: a region maps to a jurisdiction" do
    @tag subject: "model-access/FR-063/S1"
    test "a Bedrock binding in eu-central-1 is processed in :eu, and the boot passes" do
      LagrangeTestKit.Env.with_env(@bedrock)

      assert Providers.jurisdiction(:bedrock) == {:ok, :eu}
      assert %{status: :ok} = result()
    end

    @tag subject: "model-access/FR-063/S1/each-provider"
    test "anthropic is :us, vertex maps its region, the adapter reads its own" do
      getenv =
        &Map.get(
          %{
            "CLOUD_ML_REGION" => "us-east5",
            "OPENAI_COMPATIBLE_JURISDICTION" => "ru"
          },
          &1
        )

      assert Providers.jurisdiction(:anthropic, getenv) == {:ok, :us}
      assert Providers.jurisdiction(:vertex, getenv) == {:ok, :us}
      assert Providers.jurisdiction(:openai_compatible, getenv) == {:ok, :ru}
    end
  end

  describe "model-access/FR-063/S2: an unmapped region stops the boot" do
    @tag subject: "model-access/FR-063/S2"
    test "a Bedrock region the map lacks fails the boot check naming it" do
      LagrangeTestKit.Env.with_env(%{@bedrock | "AWS_REGION" => "xx-nowhere-9"})

      assert {:error, message} = Providers.jurisdiction(:bedrock)
      assert message =~ "xx-nowhere-9"
      assert %{status: :fail, fix: fix} = result()
      assert fix =~ "xx-nowhere-9"
      assert_raise ArgumentError, ~r/xx-nowhere-9/, fn -> Platform.verify!() end
    end

    @tag subject: "model-access/FR-063/S2/adapter"
    test "an adapter jurisdiction outside the known ones fails the boot check naming it" do
      LagrangeTestKit.Env.with_env(%{"OPENAI_COMPATIBLE_JURISDICTION" => "mars"})

      assert %{status: :fail, fix: fix} = result()
      assert fix =~ "mars"
    end
  end
end
