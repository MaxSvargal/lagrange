defmodule Lagrange.ModelAccess.BindingJurisdictionTest do
  @moduledoc """
  `model-access/FR-063`: a binding's jurisdiction follows from its
  provider and the deployment's region. A region the map lacks gives the
  binding no jurisdiction and a warning naming it; a misspelled adapter
  jurisdiction still stops the boot.
  """
  # protects: model-access/FR-063 -- where a binding's calls are processed, and what the boot says when it cannot tell
  # Sync: app_env -- the doctor reads the node's application env.
  use ExUnit.Case, async: false

  alias Lagrange.ModelAccess.Providers
  alias Lagrange.Platform.Application, as: Platform

  @check "Lagrange.ModelAccess.Extension.region_map"
  @bedrock %{"AWS_REGION" => "eu-central-1", "AWS_BEARER_TOKEN_BEDROCK" => "t"}

  defp result, do: Enum.find(Platform.diagnose(), &(&1.check == @check))

  describe "model-access/FR-063/S1: a region maps to a jurisdiction" do
    @tag scenario: "model-access/FR-063/S1"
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

  describe "model-access/FR-063/S2: an unmapped region boots with a warning" do
    @tag subject: "model-access/FR-063/S2/doctor"
    test "a Bedrock region the map lacks has no jurisdiction, and the doctor warns naming it" do
      LagrangeTestKit.Env.with_env(%{@bedrock | "AWS_REGION" => "xx-nowhere-9"})

      assert Providers.jurisdiction(:bedrock) == {:ok, :unknown}
      assert %{status: :warn, fix: fix} = result()
      assert fix =~ "xx-nowhere-9"

      assert ExUnit.CaptureLog.capture_log(fn -> assert :ok = Platform.check_boot!() end) =~
               "xx-nowhere-9"
    end
  end

  describe "a misspelled adapter jurisdiction" do
    @tag subject: "model-access/FR-063/adapter-jurisdiction-stops-the-boot"
    test "an adapter jurisdiction outside the known ones stops the boot naming it" do
      LagrangeTestKit.Env.with_env(%{"OPENAI_COMPATIBLE_JURISDICTION" => "mars"})

      assert %{status: :fail, fix: fix} = result()
      assert fix =~ "mars"

      assert_raise ArgumentError,
                   ~r/OPENAI_COMPATIBLE_JURISDICTION "mars"/,
                   &Platform.check_boot!/0
    end
  end
end
