defmodule Lagrange.Examples.ConstraintRefusalsTest do
  @moduledoc "`verification/FR-1235`: refusals, duplicates and read-backs derived from declarations."
  use ExUnit.Case, async: true

  alias Lagrange.Examples.Runner

  use Lagrange.Examples.Domain,
    domain: Lagrange.Resource.Test.Shop,
    resources: [Lagrange.Resource.Test.Shop.Memo, Lagrange.Resource.Test.Shop.Scrap],
    product: Lagrange.Resource.Test.Shop.Product,
    constraints: true,
    register: false

  @memo "LagrangeResourceTestShopMemo"
  @create Module.concat([__MODULE__, @memo, "Create"])
  @truncating Module.concat([__MODULE__, @memo, "CreateTruncating"])
  @update Module.concat([__MODULE__, @memo, "Update"])
  @dropping Module.concat([__MODULE__, @memo, "UpdateDropping"])
  @scrap Module.concat([__MODULE__, "LagrangeResourceTestShopScrap", "Create"])

  defp names(companion), do: Enum.map(companion.__lagrange_examples__().examples, & &1.name)

  @tag subject: "verification/FR-1235/S1"
  test "a change that swallows a too-long title fails the derived refusal" do
    assert :"title/max_length" in names(@create)
    assert :ok = Runner.run(@create, :"title/max_length", %{})

    error =
      assert_raise ExUnit.AssertionError, fn ->
        Runner.run(@truncating, :"title/max_length", %{})
      end

    assert error.message =~ "expected the invalid error on :title"
    assert error.message =~ "1 row written"
  end

  @tag subject: "verification/FR-1235/S2"
  test "a refusal message the second locale does not translate fails" do
    error =
      assert_raise ExUnit.AssertionError, fn ->
        Runner.run(@create, :"title/required", %{})
      end

    assert error.message =~ "no ru message for msgid \"is required\""
  end

  @tag subject: "verification/FR-1235/S3"
  test "a custom type's constraint is named in the summary, not derived" do
    key = "Lagrange.Resource.Test.Shop.Memo.create/sku/checksum"

    assert {key, "the kit cannot break constraint :checksum of :sku"} in __lagrange_skipped__()
    refute :"sku/checksum" in names(@create)
  end

  @tag subject: "verification/FR-1235/S4"
  test "an identity nothing enforces fails the derived duplicate" do
    assert :ok = Runner.run(@create, :"unique_title/duplicate", %{})
    assert :ok = Runner.run(@create, :"unique_code/duplicate", %{})

    error =
      assert_raise ExUnit.AssertionError, fn ->
        Runner.run(@scrap, :"unique_title/duplicate", %{})
      end

    assert error.message =~ "identity :unique_title on [:title]"
    assert error.message =~ "2 rows written"
  end

  @tag subject: "verification/FR-1235/S5"
  test "an update that drops the note fails the read-back" do
    assert :ok = Runner.run(@create, :read_back, %{})
    assert :ok = Runner.run(@update, :read_back, %{})

    error =
      assert_raise ExUnit.AssertionError, fn ->
        Runner.run(@dropping, :read_back, %{})
      end

    assert error.message =~ "read back differs: note: given"
  end
end
