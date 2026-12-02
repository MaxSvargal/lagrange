defmodule Lagrange.Loop.GateTreeChangeTest do
  # protects: coding-loop/FR-1646 a runner gate whose steps rewrite a tracked
  # file is red and names it, so no task commit records a tree the gate did
  # not judge; ignored files leave the gate as it was.
  use Lagrange.Loop.Case, async: true

  defp note(subject),
    do: %{"done" => "did it", "fragile" => "nothing", "next" => "next", "subject" => subject}

  # The scripted check, which then writes `files` into the worktree as a
  # formatting step would, a new body on every run.
  defp writing(test, files) do
    runs = :counters.new(1, [])

    fn dir, _gate, _base, _opts ->
      check = check(dir)
      :counters.add(runs, 1, 1)

      for path <- files,
          do: write!(dir, path, "defmodule A do\n  # run #{:counters.get(runs, 1)}\nend\n")

      send(test, {:gated, check.tree})
      check
    end
  end

  defp verdicts(loop),
    do: for(e <- events(loop, "verdict"), do: e.data)

  @tag scenario: "coding-loop/FR-1646/S1"
  test "a step that formats a file turns the check red", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Edit `lib/b.ex`"])}})
    steps = for n <- 1..3, do: %{write: %{"lib/b.ex" => "b #{n}"}, note: note("Edit b")}

    {{:ok, outcome, loop}, script} =
      run_loop(root, ["c"], steps, check: writing(self(), ["lib/a.ex"]))

    assert outcome in [:waiting, :stalled]

    [run | _] = runs(loop)
    assert subjects(root, run.branch) == []

    [_first, second | _] = ScriptedAgent.requests(script)
    assert second.prompt =~ "gate changed tracked files: lib/a.ex"

    refute Enum.any?(verdicts(loop), &(&1["passed"] == true))
  end

  @tag scenario: "coding-loop/FR-1646/S2"
  test "a gate that writes only ignored files is judged as before", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 Edit `lib/b.ex`"])}},
        files: %{".gitignore" => "/_build/\n"}
      )

    {{:ok, :converged, loop}, _script} =
      run_loop(root, ["c"], [%{write: %{"lib/b.ex" => "b"}, note: note("Edit b")}],
        check: writing(self(), ["_build/x"])
      )

    [run] = runs(loop)
    assert subjects(root, run.branch) == ["Edit b"]
    committed = git!(root, ["rev-parse", "#{run.branch}^{tree}"])

    gated = for {:gated, tree} <- Process.info(self(), :messages) |> elem(1), do: tree
    assert committed in gated
  end
end
