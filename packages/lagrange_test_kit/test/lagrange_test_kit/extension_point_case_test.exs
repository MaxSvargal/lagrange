defmodule LagrangeTestKit.ExtensionPointCaseTest do
  use ExUnit.Case, async: true

  alias LagrangeTestKit.ExtensionPointCase

  @point [id: "fixture-deployment/FR-0000", name: "host_packages", merge: :append]
  @kernel {:kernel, ["git", "curl"]}

  defp gather(_point, contributions, _opts),
    do: {:ok, contributions |> Enum.flat_map(&elem(&1, 1)) |> Enum.uniq()}

  defp product(declared) do
    [
      point: @point,
      contributor: :product,
      contribution: ["qpdf"],
      others: [@kernel],
      gather: &gather/3,
      read: fn -> elem(@kernel, 1) ++ declared end
    ]
  end

  @tag scenario: "platform/FR-267/S1"
  test "a product proves its contribution" do
    assert ExtensionPointCase.assert_contribution(product(["qpdf"])) == ["git", "curl", "qpdf"]

    error =
      assert_raise ExUnit.AssertionError, fn ->
        ExtensionPointCase.assert_contribution(product([]))
      end

    assert error.message =~ "host_packages"
    assert error.message =~ "not in effect"
  end

  test "a contribution in the wrong place fails" do
    opts = Keyword.put(product(["qpdf"]), :read, fn -> ["qpdf", "git", "curl"] end)
    opts = Keyword.put(opts, :contribution, ["qpdf", "curl"])

    assert_raise ExUnit.AssertionError, fn -> ExtensionPointCase.assert_contribution(opts) end
  end

  test "a refused contribution fails naming the point" do
    opts =
      Keyword.put(product(["qpdf"]), :gather, fn _, _, _ -> {:error, "name: expected string"} end)

    error =
      assert_raise ExUnit.AssertionError, fn -> ExtensionPointCase.assert_contribution(opts) end

    assert error.message =~ "host_packages"
    assert error.message =~ "expected string"
  end
end
