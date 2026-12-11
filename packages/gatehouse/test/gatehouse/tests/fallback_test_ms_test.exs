defmodule Gatehouse.Tests.FallbackTestMsTest do
  @moduledoc "The per-test fallback time is the `tests: [fallback_test_ms:]` setting (`testing/FR-1606`)."
  use ExUnit.Case, async: true

  # protects: testing/FR-1606: a store with no recorded test predicts an unrecorded file at the product's own per-test time

  alias Gatehouse.Tests.{Prediction, Settings}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp project!(tmp, name, extra) do
    dir = Path.join(tmp, name)
    File.mkdir_p!(Path.join(dir, "a/test"))
    File.write!(Path.join(dir, ".gatehouse.exs"), "[tests: [#{extra}]]\n")
    body = Enum.map_join(1..4, "\n", &~s(  test "t#{&1}" do\n    :ok\n  end))

    File.write!(
      Path.join(dir, "a/test/x_test.exs"),
      "defmodule T do\n  use ExUnit.Case\n#{body}\nend\n"
    )

    dir
  end

  defp predicted(root, tests) do
    per_test = Prediction.per_test(tests, "a", Settings.get(root).fallback_test_ms)
    Prediction.fill(%{}, ["test/x_test.exs"], Path.join(root, "a"), per_test)["test/x_test.exs"]
  end

  @tag scenario: "testing/FR-1606/S1"
  test "S1: the setting replaces the constant", %{tmp_dir: tmp} do
    root = project!(tmp, "set", "fallback_test_ms: 1500")
    assert predicted(root, []) == 6_000
  end

  @tag scenario: "testing/FR-1606/S2"
  test "S2: the default is today's value", %{tmp_dir: tmp} do
    root = project!(tmp, "unset", "")
    assert Settings.get(root).fallback_test_ms == 100
    assert predicted(root, []) == 400
  end

  @tag scenario: "testing/FR-1606/S3"
  test "S3: a recorded median still wins", %{tmp_dir: tmp} do
    root = project!(tmp, "median", "fallback_test_ms: 1500")
    tests = [{"a/test/y_test.exs", [{"t1", 40}, {"t2", 40}, {"t3", 40}]}]
    per_test = Prediction.per_test(tests, "a", Settings.get(root).fallback_test_ms)
    assert per_test * 3 == 120
  end

  @tag scenario: "testing/FR-1606/S4"
  test "S4: a bad value is refused", %{tmp_dir: tmp} do
    for {value, name} <- [{"0", "zero"}, {"1.5", "float"}] do
      root = project!(tmp, name, "fallback_test_ms: #{value}")

      assert_raise ArgumentError, ~r/fallback_test_ms/, fn -> Settings.get(root) end
    end
  end
end
