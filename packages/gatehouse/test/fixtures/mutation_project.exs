%{
  ".gitignore" => "_build/\ndeps/\n",
  ".gatehouse.exs" => """
  [
    tests: [sources: ["lib/**/*.ex"], tests: ["test/**/*_test.exs"], globals: ["mix.lock"]],
    mutation: [sources: ["lib/**/*.ex"]]
  ]
  """,
  "mix.lock" => "%{}\n",
  "mix.exs" => """
  defmodule Demo.MixProject do
    use Mix.Project

    def project, do: [app: :demo, version: "0.1.0", deps: []]
  end
  """,
  "lib/demo/limits.ex" => """
  defmodule Demo.Limits do
    def adult?(age), do: age >= 18

    def label(n) do
      if n > 100, do: "big", else: "small"
    end

    def countdown(0), do: :done
    def countdown(n) when n > 0, do: countdown(n - 1)
  end
  """,
  "lib/demo/shapes.ex" => """
  defmodule Demo.Shapes do
    def compare(a, b), do: a < b
    def add(a, b), do: a + b
    def both(a, b), do: a and b
    def positive(n) when is_integer(n), do: n
    def fetch(map), do: {:ok, map}
    def shout(s), do: s |> String.trim() |> String.upcase()
    def limit, do: 10
    def pick(x), do: if(x, do: :yes, else: :no)
  end
  """,
  "test/test_helper.exs" => """
  ExUnit.start()
  if mutant = System.get_env("GATEHOUSE_MUTANT"), do: Code.require_file(mutant)
  """,
  "test/demo/limits_test.exs" => """
  defmodule Demo.LimitsTest do
    use ExUnit.Case, async: true

    test "eighteen is adult and seventeen is not" do
      assert Demo.Limits.adult?(18)
      refute Demo.Limits.adult?(17)
    end

    test "a small number is labelled small" do
      assert Demo.Limits.label(1) == "small"
    end

    test "a countdown from three is done" do
      assert Demo.Limits.countdown(3) == :done
    end
  end
  """
}
