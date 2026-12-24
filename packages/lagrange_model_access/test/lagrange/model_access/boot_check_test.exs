defmodule Lagrange.ModelAccess.BootCheckTest do
  use ExUnit.Case, async: true

  alias Lagrange.Billing.Rates
  alias Lagrange.Metering.Changes.DeidentifyTenantRecords
  alias Lagrange.Platform.Application, as: Platform
  alias Lagrange.Platform.Test.FixtureProduct
  alias Lagrange.Platform.TestRepo
  alias Lagrange.Product.Declaration

  setup do
    LagrangeTestKit.Config.with_config(:lagrange_engine, %{
      Lagrange.Engine.Roles.Model =>
        Keyword.put(
          Lagrange.Engine.Config.of(Lagrange.Engine.Roles.Model),
          :verify_at_boot?,
          false
        )
    })
  end

  @tag scenario: "platform/FR-068/S1"
  test "a release with no product configured does not boot" do
    LagrangeTestKit.Config.without_config(:lagrange_kernel, [:product])

    error = assert_raise ArgumentError, &Platform.check_boot!/0
    assert error.message =~ "config :lagrange_kernel, product:"
    assert error.message =~ "config/config.exs"
  end

  @tag scenario: "platform/FR-068/S2"
  test "a release naming a declared product boots and serves that declaration" do
    assert :ok = Platform.check_boot!()
    assert Declaration.get().product == FixtureProduct
    assert Declaration.identity() == Lagrange.Product.Info.identity(FixtureProduct)
  end

  @tag subject: "Lagrange.Platform.Application/ash-domains-of-apps-built-on-the-product"
  test "a product held by an app the extensions build on boots without an Ash-domain warning" do
    log = ExUnit.CaptureLog.capture_log(fn -> assert :ok = Platform.check_boot!() end)

    refute log =~ "declares the Ash domain Lagrange.ModelAccess"
  end

  @tag scenario: "platform/FR-068/S3"
  test "every failing boot check is reported in one raise" do
    checks = [
      fn %{product: FixtureProduct} -> {:error, "the first check failed"} end,
      fn _declaration -> :ok end,
      fn _declaration -> {:error, "the second check failed"} end
    ]

    error = assert_raise ArgumentError, fn -> Platform.check!(checks) end
    assert error.message =~ "the first check failed"
    assert error.message =~ "the second check failed"
  end

  @tag scenario: "platform/FR-068/S3/missing-product-beside-others"
  test "a missing product is reported beside every other failing check" do
    LagrangeTestKit.Config.without_config(:lagrange_kernel, [:product])

    error =
      assert_raise ArgumentError, fn ->
        Platform.check!([fn nil -> {:error, "the other check failed"} end])
      end

    assert error.message =~ "config :lagrange_kernel, product:"
    assert error.message =~ "the other check failed"
  end

  @tag scenario: "platform/FR-068/S4"
  test "a product that is not a declaration does not boot" do
    for product <- [Lagrange.ModelAccess.BootCheckTest.Missing, Enum] do
      LagrangeTestKit.Config.with_config(:lagrange_kernel, product: product)

      error = assert_raise ArgumentError, &Platform.check_boot!/0
      assert error.message =~ inspect(product)
      assert error.message =~ "not a product declaration"
    end
  end

  @tag scenario: "platform/FR-068/S5"
  test "the guard runs as a boot check, and a product's own guard child still starts" do
    children =
      Lagrange.Platform.tree(TestRepo, [],
        oban: Lagrange.Platform.oban_config(TestRepo, queues: [commands: 1])
      )

    children = Enum.flat_map(children, &Lagrange.Platform.Bulkhead.children/1)
    refute Enum.any?(children, &match?(%{start: {Lagrange.Storage.Repository.Guard, _, _}}, &1))

    assert {:ok, pid} =
             Supervisor.start_link([Lagrange.Storage.Repository.Guard], strategy: :one_for_one)

    assert Supervisor.which_children(pid) == []
    Supervisor.stop(pid)

    LagrangeTestKit.Config.with_config(:lagrange_storage, %{
      Lagrange.Storage.Repository.Guard => [verify_at_boot?: true]
    })

    LagrangeTestKit.Env.with_env(%{"PATH" => "/nonexistent"})

    assert assert_raise(ArgumentError, &Platform.check_boot!/0).message =~
             "cannot run git on this node"
  end

  @tag scenario: "platform/FR-070/S1"
  test "sign-in links carry the base URL a product maps from its own variable" do
    LagrangeTestKit.Config.with_config(:lagrange_kernel,
      identity_base_url: "https://reelsberry.test/"
    )

    assert Lagrange.Accounts.IdentityUrl.absolute("/sign-in/token") ==
             "https://reelsberry.test/sign-in/token"
  end

  @tag scenario: "platform/FR-070/S2"
  test "an unset de-identification key is reported at boot by its config name" do
    LagrangeTestKit.Config.without_config(:lagrange_kernel, [DeidentifyTenantRecords])

    error = assert_raise ArgumentError, &Platform.check_boot!/0
    assert error.message =~ "LAGRANGE_DEIDENTIFICATION_KEY"
    assert failures(error) == 1
  end

  @tag scenario: "platform/FR-070/S3"
  test "a missing identity sender and a short key stop the boot in one raise" do
    LagrangeTestKit.Config.without_config(:lagrange_kernel, [:identity_from])

    LagrangeTestKit.Config.with_config(:lagrange_kernel, %{
      DeidentifyTenantRecords => [key: String.duplicate("k", 16)]
    })

    error = assert_raise ArgumentError, &Platform.check_boot!/0
    assert error.message =~ "config :lagrange_kernel, :identity_from"
    assert error.message =~ "#{inspect(DeidentifyTenantRecords)}, key:` must be at least 32 bytes"
    assert failures(error) == 2
  end

  @tag scenario: "platform/FR-070/S4"
  test "the Lagrange.Billing rates win over the old key, with one warning at boot" do
    LagrangeTestKit.Config.with_config(:lagrange_billing, %{
      Lagrange.Billing => [rates: "USD:EUR=0.5"],
      Rates => [rates: "USD:EUR=0.9"]
    })

    {:ok, log} = ExUnit.CaptureLog.with_log(&Platform.check_boot!/0)

    assert {:ok, 500, _rate} = Rates.convert(1_000, "USD", "EUR")
    assert length(String.split(log, "Lagrange.Billing.Rates, rates:")) == 2
  end

  @tag scenario: "model-access/FR-063/S2"
  test "a Bedrock binding in an unmapped region boots with one warning and resolves as before" do
    LagrangeTestKit.Env.with_env(%{
      "AWS_REGION" => "ap-northeast-1",
      "AWS_BEARER_TOKEN_BEDROCK" => "t"
    })

    LagrangeTestKit.Config.without_config(:lagrange_model_access, [:residency])

    {:ok, log} = ExUnit.CaptureLog.with_log(&Platform.check_boot!/0)

    assert length(String.split(log, "ap-northeast-1")) == 2

    binding = %{
      model: "claude-sonnet-5-5",
      provider: :bedrock,
      backend: :delegated_cli,
      version: nil
    }

    tiers = %{fast: binding, balanced: binding, reasoning: binding}

    context = %Lagrange.Engine.Profiles.Context{
      tiers: tiers,
      sends: [:personal],
      residency: Lagrange.ModelAccess.EngineModels.residency(),
      candidates:
        Map.new(tiers, fn {tier, b} -> {tier, Lagrange.ModelAccess.EngineModels.candidates(b)} end)
    }

    assert %{provider: :bedrock, refusal: nil} =
             Lagrange.Engine.Profiles.resolve("reader.size", context)
  end

  defp failures(error), do: length(String.split(error.message, "\n  * ")) - 1
end
