defmodule Gatehouse.ReviewMutantsTest do
  @moduledoc "`verification/FR-907`: the report shows which changes no test would catch."
  use ExUnit.Case, async: true

  alias Gatehouse.Mutation.Mutant
  alias Gatehouse.Review.{Diff, Mutants}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp mutant(file, line, function, operator \\ :comparison) do
    %Mutant{
      id: "#{file}:#{line}:#{operator}:0",
      file: file,
      line: line,
      module: Demo.Limits,
      function: function,
      operator: operator,
      from: "age >= 18",
      to: "age > 18"
    }
  end

  defp clock(step) do
    counter = :counters.new(1, [])

    fn ->
      :counters.add(counter, 1, step)
      :counters.get(counter, 1)
    end
  end

  defp run(dir, mutants, runner, opts) do
    Mutants.run(
      %Diff{root: dir, base: "main"},
      [plan: fn _root, _opts -> mutants end, runner: runner] ++ opts
    )
  end

  @tag scenario: "verification/FR-907/S1"
  test "a mutant every covering test passes is named with its file, line and mutation",
       %{tmp_dir: dir} do
    planned = [
      mutant("lib/demo/limits.ex", 2, {:adult?, 1}),
      mutant("lib/demo/limits.ex", 5, {:label, 1})
    ]

    runner = fn mutants, _root, _opts ->
      Enum.map(mutants, fn
        %{line: 2} = m -> %{m | outcome: :survived, tests: ["test/demo/limits_test.exs"]}
        m -> %{m | outcome: :killed}
      end)
    end

    assert {:ok, [finding]} = run(dir, planned, runner, clock: clock(1), budget: 1_000)

    assert {finding.file, finding.line, finding.rule} ==
             {"lib/demo/limits.ex", 2, "mutant.survived"}

    assert finding.claim =~ "comparison `age >= 18` -> `age > 18` in Demo.Limits.adult?/1"
  end

  @tag scenario: "verification/FR-907/S2"
  test "the clauses past the budget are listed as unchecked", %{tmp_dir: dir} do
    planned = [
      mutant("lib/a.ex", 3, {:first, 1}),
      mutant("lib/b.ex", 7, {:second, 1}),
      mutant("lib/b.ex", 4, {:third, 0})
    ]

    test = self()

    runner = fn mutants, _root, _opts ->
      send(test, {:ran, Enum.map(mutants, & &1.file)})
      Enum.map(mutants, &%{&1 | outcome: :killed})
    end

    assert {:ok, findings} = run(dir, planned, runner, clock: clock(60), budget: 100)
    assert_received {:ran, ["lib/a.ex"]}
    refute_received {:ran, _}

    assert [{"lib/b.ex", 4, "mutant.unchecked"}, {"lib/b.ex", 7, "mutant.unchecked"}] =
             Enum.map(findings, &{&1.file, &1.line, &1.rule})

    assert Enum.map(findings, & &1.claim) == [
             "Demo.Limits.third/0 is unchecked: the 100 ms mutant budget ran out before it.",
             "Demo.Limits.second/1 is unchecked: the 100 ms mutant budget ran out before it."
           ]
  end
end
