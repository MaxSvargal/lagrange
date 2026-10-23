%{
  "mix.exs" => """
  defmodule SeededPackage.MixProject do
    use Mix.Project

    def project, do: [app: :seeded_package, version: "0.1.0", elixir: "~> 1.17", deps: []]
  end
  """,
  "test/test_helper.exs" => """
  :ets.new(:seeded_package, [:named_table, :public])
  ExUnit.start()
  """,
  "test/order_test.exs" => """
  defmodule SeededPackage.OrderTest do
    # Sync: the two tests share one table on purpose, so their order decides the outcome.
    use ExUnit.Case, async: false

    test "writes a value" do
      :ets.insert(:seeded_package, {:value, 1})
    end

    test "reads what the other wrote" do
      assert [{:value, 1}] = :ets.lookup(:seeded_package, :value)
    end
  end
  """
}
