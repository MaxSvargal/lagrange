# protects: testing/FR-1381
defmodule Gatehouse.Tests.CoverageTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.Coverage

  @a "test/shop/a_test.exs"
  @b "test/shop/b_test.exs"

  defp run(events, opts \\ []) do
    state = Coverage.new(Keyword.merge([app: "", reading: %{}], opts))

    events
    |> Enum.reduce(state, fn {event, reading}, state -> Coverage.step(state, event, reading) end)
    |> Coverage.part()
  end

  @tag scenario: "testing/FR-1381/S1"
  test "a module counts for the test module that ran it" do
    part =
      run([
        {{:module_started, ATest, @a}, %{}},
        {{:module_finished, ATest, @a}, %{"Shop.X" => 3}},
        {{:module_started, BTest, @b}, %{"Shop.X" => 3}},
        {{:module_finished, BTest, @b}, %{"Shop.X" => 3, "Shop.Y" => 1}},
        {:suite_finished, %{"Shop.X" => 3, "Shop.Y" => 1}}
      ])

    assert part.tests == %{@a => ["Shop.X"], @b => ["Shop.Y"]}
    assert part.load == []
  end

  @tag scenario: "testing/FR-1381/S2"
  test "concurrent test modules share what ran" do
    part =
      run([
        {{:module_started, ATest, @a}, %{}},
        {{:module_started, BTest, @b}, %{}},
        {{:module_finished, BTest, @b}, %{"Shop.X" => 2}},
        {{:module_finished, ATest, @a}, %{"Shop.X" => 2}},
        {:suite_finished, %{"Shop.X" => 2}}
      ])

    assert part.tests == %{@a => ["Shop.X"], @b => ["Shop.X"]}
  end

  @tag scenario: "testing/FR-1381/S3"
  test "code run outside every test module counts for the app" do
    part =
      run(
        [
          {{:module_started, ATest, @a}, %{"Shop.H" => 1}},
          {{:module_finished, ATest, @a}, %{"Shop.H" => 1, "Shop.X" => 1}},
          {:suite_finished, %{"Shop.H" => 2, "Shop.X" => 1}}
        ],
        app: "packages/shop",
        loaded: ["Shop.Application"]
      )

    assert part.app == "packages/shop"
    assert part.tests == %{@a => ["Shop.X"]}
    assert part.load == ["Shop.Application", "Shop.H"]
  end

  test "parts of one file from two VMs merge" do
    one = %{app: "", tests: %{@a => ["Shop.X"]}, load: ["Shop.H"]}
    two = %{app: "", tests: %{@a => ["Shop.Y"], @b => ["Shop.Y"]}, load: ["Shop.G"]}

    assert Coverage.merge([one, two]) == %{
             tests: %{@a => ["Shop.X", "Shop.Y"], @b => ["Shop.Y"]},
             load: %{"" => ["Shop.G", "Shop.H"]}
           }
  end
end
