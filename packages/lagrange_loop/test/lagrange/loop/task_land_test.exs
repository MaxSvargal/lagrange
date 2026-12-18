# protects: coding-loop/FR-10175 a converged task lands on its precommit at once, never waiting for the change's last task
defmodule Lagrange.Loop.TaskLandTest do
  use Lagrange.Loop.Case, async: true

  @config "[models: [coder: \"opus\", fallback: \"sonnet\"]]"

  test "coding-loop/FR-10175/S1 a converged task lands while a later task of its change waits",
       %{dir: dir} do
    change =
      planned("status: approved\n", %{
        tasks:
          tasks([
            "1.1 Edit `lib/c1.ex` {tokens: 1000}",
            "1.2 Check the level by hand {person: machine}"
          ])
      })

    root = repo!(dir, %{"c" => change}, config: @config)

    {{:ok, _outcome, loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/c1.ex" => "ok 1"}}], review: [])

    assert [%{data: %{"task" => "1.1", "merge" => merge}}] = events(loop, "task_landed")
    assert merge == git!(root, ["rev-parse", "main"])
    assert git!(root, ["show", "main:lib/c1.ex"]) == "ok 1"
    assert Path.wildcard(Path.join(root, "openspec/changes/archive/*-c")) == []
  end
end
