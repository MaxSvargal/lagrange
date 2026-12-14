# protects: coding-loop/FR-269 an archive run judges the archived tree with the archive gate and reruns only the finish gate steps whose input key the archive diff changed
defmodule Lagrange.Loop.FinishArchiveCheapTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Stand.ScriptedAgent

  @req "x/FR-#{300 + 1}"
  @spec_text """
  ## ADDED Requirements

  ### Requirement: `#{@req}` - a level

  The app SHALL keep a level.

  #### Scenario: kept {##{@req}/S1}
  - **WHEN** an item is saved
  - **THEN** its level is kept
  """

  @keyed """
  defmodule CTest do
    use ExUnit.Case

    @tag scenario: "#{@req}/S1"
    test "kept", do: assert(true)
  end
  """

  defp steps(_wt) do
    run = fn _argv -> :ok end

    [
      %Gatehouse.Step{name: "test", run: run, fix: nil, reads: [content: ["test/**"], paths: []]},
      %Gatehouse.Step{name: "lint", run: run, fix: nil, reads: [content: ["lib/**"], paths: []]},
      %Gatehouse.Step{name: "build", run: run, fix: nil, reads: [content: ["lib/**"], paths: []]}
    ]
  end

  defp fixture(dir, archive) do
    ticked = String.replace(tasks(["1.1 Edit `lib/c1.ex` {tokens: 1000}"]), "- [ ]", "- [x]")
    change = planned("status: approved\n", %{tasks: ticked, spec: @spec_text, files: %{}})

    repo!(dir, %{"c" => change},
      config:
        "[models: [coder: \"opus\", fallback: \"sonnet\"], archive_gate: [\"true\"], archive: #{inspect(archive)}]",
      files: %{"lib/c1.ex" => "ok\n", "test/c_test.exs" => @keyed}
    )
  end

  defp gates do
    receive do
      {:check, gate, _base, _tree} -> [gate | gates()]
    after
      0 -> []
    end
  end

  defp run(root) do
    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [],
        review: [verdict("pass")],
        finish_steps: &steps/1,
        base_pass: fn _ -> true end
      )

    assert ScriptedAgent.requests(script) == []
    {loop, gates()}
  end

  @tag scenario: "coding-loop/FR-269/S6"
  test "coding-loop/FR-269/S6 an archive that touches only specs runs no code step", %{dir: dir} do
    {loop, gates} = run(fixture(dir, []))

    assert gates == []
    assert [%{data: %{"run" => [], "reused" => reused}}] = events(loop, "archive_gate")
    assert Enum.sort(reused) == ["build", "lint", "test"]
    assert [_] = events(loop, "landed")
  end

  @tag scenario: "coding-loop/FR-269/S7"
  test "coding-loop/FR-269/S7 an archive that changes a file a code step reads runs that step",
       %{dir: dir} do
    {loop, gates} = run(fixture(dir, ["printf '\\n# archived\\n' >> test/c_test.exs"]))

    assert gates == ["prepush"]
    assert [%{data: %{"run" => ["test"], "reused" => reused}}] = events(loop, "archive_gate")
    assert Enum.sort(reused) == ["build", "lint"]
    assert [_] = events(loop, "landed")
  end
end
