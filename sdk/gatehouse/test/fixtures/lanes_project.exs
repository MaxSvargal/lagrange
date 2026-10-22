mix = fn app ->
  """
  defmodule #{Macro.camelize(app)}.MixProject do
    use Mix.Project

    def project, do: [app: :#{app}, version: "0.1.0", elixir: "~> 1.17", deps: []]
  end
  """
end

%{
  "one/mix.exs" => mix.("one"),
  "one/test/test_helper.exs" => "ExUnit.start()\n",
  "one/test/steady_test.exs" => """
  defmodule One.SteadyTest do
    use ExUnit.Case, async: true

    test "holds", do: assert(1 + 1 == 2)
  end
  """,
  "two/mix.exs" => mix.("two"),
  "two/test/test_helper.exs" => "ExUnit.start()\n",
  "two/test/flaky_test.exs" => """
  defmodule Two.FlakyTest do
    use ExUnit.Case, async: true

    test "fails on its first run only" do
      marker = Path.expand("../flaky.marker", __DIR__)
      first? = not File.exists?(marker)
      File.write!(marker, "")
      refute first?
    end
  end
  """
}
