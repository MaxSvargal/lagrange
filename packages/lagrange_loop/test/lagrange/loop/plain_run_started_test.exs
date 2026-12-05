defmodule Lagrange.Loop.PlainRunStartedTest do
  # protects: coding-loop/FR-262 a unit's `run --loop` of a loop a plain
  # `run` started, with no `watch_started` event, runs on its own options,
  # and status names such a live loop a plain run.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Status, Watch}
  alias Lagrange.Loop.Store.LoopMove

  test "a loop with no watch_started event runs on the given options", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})

    {:ok, loop} =
      LoopMove.start(%{repo_root: root, changes: ["c"], base: "main", kind: "code"})

    me = self()

    runner = fn _root, kind, changes, opts ->
      send(me, {:ran, kind, changes, opts})
      {:ok, :converged, loop}
    end

    Watch.run_started(root, String.slice(loop.id, 0, 8), runner: runner, identity: "A", base: "b")

    assert_received {:ran, "code", ["c"], opts}
    assert opts[:base] == "b"
    assert opts[:depends] == %{}
    refute Keyword.has_key?(opts, :from)
    assert Status.report(root) =~ "loop #{String.slice(loop.id, 0, 8)} c: running (plain run)"
  end
end
