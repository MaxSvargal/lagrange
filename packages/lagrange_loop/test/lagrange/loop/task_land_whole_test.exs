# protects: coding-loop/FR-10311 a whole change, a contract edit and a {land: with ID} group wait instead of landing alone
defmodule Lagrange.Loop.TaskLandWholeTest do
  use Lagrange.Loop.Case, async: true

  @config "[models: [coder: \"opus\", fallback: \"sonnet\"]]"
  @wait %{
    "done" => "nothing",
    "fragile" => "nothing",
    "next" => "wait",
    "blocked" => %{"kind" => "waits_on_change", "on" => "x", "evidence" => "openspec list: x"}
  }

  defp root!(dir, meta, lines),
    do: repo!(dir, %{"c" => planned(meta, %{tasks: tasks(lines)})}, config: @config)

  @tag scenario: "coding-loop/FR-10311/S1"
  test "a task of a land: whole change is not queued alone", %{dir: dir} do
    root =
      root!(dir, "status: approved\nland: whole\n", [
        "1.1 Edit `lib/c1.ex`",
        "1.2 Edit `lib/c2.ex`"
      ])

    {{:ok, :waiting, loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/c1.ex" => "ok 1"}}, %{note: @wait}], review: [])

    assert Enum.find(runs(loop), &(&1.task == "1.1")).state == :converged
    assert events(loop, "task_land_queued") == []
    assert {:error, _} = Lagrange.Loop.Git.run(root, ["show", "main:lib/c1.ex"])
  end

  @tag scenario: "coding-loop/FR-10311/S2"
  test "a {land: with ID} group lands as one entry after its last task", %{dir: dir} do
    root =
      root!(dir, "status: approved\n", [
        "1.1 Edit `lib/c1.ex` {land: with 1.2}",
        "1.2 Edit `lib/c2.ex` {land: with 1.1}",
        "1.3 Edit `lib/c3.ex`"
      ])

    {{:ok, :waiting, loop}, _} =
      run_loop(
        root,
        ["c"],
        [
          %{write: %{"lib/c1.ex" => "ok 1"}},
          %{write: %{"lib/c2.ex" => "ok 2"}},
          %{note: @wait}
        ],
        review: []
      )

    assert [%{data: %{"task" => "1.2"}}] = events(loop, "task_land_queued")
    assert [%{data: %{"task" => "1.2"}}] = events(loop, "task_landed")
    assert git!(root, ["show", "main:lib/c1.ex"]) == "ok 1"
    assert git!(root, ["show", "main:lib/c2.ex"]) == "ok 2"
  end

  @tag scenario: "coding-loop/FR-10311/S3"
  test "a task touching its change's proposed contract waits for the finish", %{dir: dir} do
    root = root!(dir, "status: approved\n", ["1.1 Edit the contract", "1.2 Edit `lib/c2.ex`"])
    contract = "openspec/changes/c/proposed/contract.yaml"

    {{:ok, :waiting, loop}, _} =
      run_loop(root, ["c"], [%{write: %{contract => "resources: []\n"}}, %{note: @wait}],
        review: []
      )

    assert Enum.find(runs(loop), &(&1.task == "1.1")).state == :converged
    assert events(loop, "task_land_queued") == []
  end
end
