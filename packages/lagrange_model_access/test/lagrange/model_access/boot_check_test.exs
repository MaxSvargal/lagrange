defmodule Lagrange.ModelAccess.BootCheckTest do
  use ExUnit.Case, async: true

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
    LagrangeTestKit.Config.without_config(:lagrange_platform, [:product])

    error = assert_raise ArgumentError, &Platform.boot!/0
    assert error.message =~ "config :lagrange_platform, product:"
    assert error.message =~ "config/config.exs"
  end

  @tag scenario: "platform/FR-068/S2"
  test "a release naming a declared product boots and serves that declaration" do
    assert :ok = Platform.boot!()
    assert Declaration.get().product == FixtureProduct
    assert Declaration.identity() == Lagrange.Product.Info.identity(FixtureProduct)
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

  @tag scenario: "platform/FR-068/S3"
  test "a missing product is reported beside every other failing check" do
    LagrangeTestKit.Config.without_config(:lagrange_platform, [:product])

    error =
      assert_raise ArgumentError, fn ->
        Platform.check!([fn nil -> {:error, "the other check failed"} end])
      end

    assert error.message =~ "config :lagrange_platform, product:"
    assert error.message =~ "the other check failed"
  end

  @tag scenario: "platform/FR-068/S4"
  test "a product that is not a declaration does not boot" do
    for product <- [Lagrange.ModelAccess.BootCheckTest.Missing, Enum] do
      LagrangeTestKit.Config.with_config(:lagrange_platform, product: product)

      error = assert_raise ArgumentError, &Platform.boot!/0
      assert error.message =~ inspect(product)
      assert error.message =~ "not a product declaration"
    end
  end

  @tag scenario: "platform/FR-068/S5"
  test "the platform's guard starts first, and beside a product's own guard" do
    [guard | _] = Platform.children(TestRepo, [], oban: Platform.oban_config(TestRepo, queues: [commands: 1]))

    assert %{start: {Lagrange.Storage.Repository.Guard, :start_link, _}} = guard
    assert {:ok, pid} = Supervisor.start_link([Lagrange.Storage.Repository.Guard, guard], strategy: :one_for_one)
    assert Supervisor.which_children(pid) == []
    Supervisor.stop(pid)
  end
end
