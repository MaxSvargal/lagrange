defmodule Gatehouse.RefusalPersonPathTest do
  @moduledoc "A refusal that defers to a person names the command that carries their act (`verification/FR-9134`)."
  # protects: verification/FR-9134
  use ExUnit.Case, async: true

  import Gatehouse.GitFixture

  alias Gatehouse.SourceRules.TestIntegrity

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @steps Path.expand("../../lib/gatehouse/steps.ex", __DIR__)
  @table Path.expand("../../priv/refusal_fixes.tsv", __DIR__)
  @command ~r/`mix [a-z]/

  defp step_fixes do
    for [name] <-
          Regex.scan(~r/^  def step\(:"?([a-z_.]+)"?\) do$/m, File.read!(@steps),
            capture: :all_but_first
          ),
        {:edit, text} <- [Gatehouse.Steps.step(String.to_atom(name)).fix],
        do: {"step #{name}", text}
  end

  defp table_rows do
    for row <- String.split(File.read!(@table), "\n", trim: true),
        not String.starts_with?(row, "#"),
        [key, text] = String.split(row, "\t", parts: 2),
        do: {key, text}
  end

  @tag scenario: "verification/FR-9134/S1"
  test "verification/FR-9134/S1 every person-deferring fix names a command" do
    fixes = step_fixes() ++ table_rows()
    assert length(fixes) > 40

    silent = for {key, text} <- fixes, text =~ ~r/\bperson\b/, not (text =~ @command), do: key

    assert silent == []
  end

  @tag scenario: "verification/FR-9134/S2"
  test "verification/FR-9134/S2 test_integrity names the instruct task", %{tmp_dir: dir} do
    tests =
      "defmodule XTest do\n  use ExUnit.Case\n\n  test \"x\" do\n    assert X.run() == 1\n  end\nend\n"

    repo!(dir, %{
      ".gatehouse.exs" => "[]\n",
      "lib/x.ex" => "defmodule X do\n  def run, do: 1\nend\n",
      "test/x_test.exs" => tests
    })

    git!(dir, ["checkout", "-q", "-b", "work"])
    put!(dir, "test/x_test.exs", String.replace(tests, "    assert X.run() == 1\n", ""))

    assert {:error, text} = TestIntegrity.run(dir, actor: :agent, config: [])
    assert text =~ "mix gatehouse.instruct"
  end
end
