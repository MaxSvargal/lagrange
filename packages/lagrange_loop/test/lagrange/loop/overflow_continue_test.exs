# protects: coding-loop/FR-377 a note-less halt at a wall (the context budget or the session spend) continues in a fresh session while its session moves the tree
defmodule Lagrange.Loop.OverflowContinueTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Stand.ScriptedAgent

  @budget "[session_tokens: 220_000, soft_share: 0.8]"
  @halt [100_000, 230_000, 240_000]

  defp root!(dir, config \\ @budget),
    do: repo!(dir, %{"c" => %{tasks: tasks(["1.1 Build the lot"])}}, config: config)

  @tag scenario: "coding-loop/FR-377/S1"
  test "the first note-less halt at the budget continues in a fresh session", %{dir: dir} do
    root = root!(dir)
    test = self()

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "wip"}, calls: @halt},
        %{
          run: fn request ->
            send(test, {:second_tree, File.read(Path.join(request.cwd, "lib/a.ex"))})
          end,
          write: %{"lib/b.ex" => "done"}
        }
      ])

    assert [%{data: overflow}] = events(loop, "overflow")
    assert overflow["kind"] == "hard"
    assert overflow["outcome"] == "continue"
    assert overflow["note"] == nil

    [first, second] = ScriptedAgent.requests(script)
    assert first.halted
    refute second.halted
    assert second.resume == nil
    refute second.session == first.session
    assert_received {:second_tree, {:ok, "wip"}}

    [run] = runs(loop)
    assert run.state == :converged
  end

  @tag scenario: "coding-loop/FR-377/S2"
  test "the second note-less halt parks choose with one repair", %{dir: dir} do
    root = root!(dir, "[session_tokens: 220_000, soft_share: 0.8, repairs: 1, change_spend: 10]")

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "wip"}, calls: @halt},
        %{write: %{"lib/a.ex" => "more"}, calls: @halt},
        %{write: %{"lib/a.ex" => "done"}}
      ])

    assert Enum.map(events(loop, "overflow"), & &1.data["outcome"]) == ["continue", "choose"]
    assert [_third] = ScriptedAgent.left(script)

    [run] = runs(loop)
    assert run.state == :waiting
    assert run.ask =~ "overflow: choose continue, split or rewrite for task 1.1"
  end

  @tag scenario: "coding-loop/FR-377/S2"
  test "note-less halts park choose once the continues are used up", %{dir: dir} do
    root = root!(dir, "[session_tokens: 220_000, soft_share: 0.8, repairs: 2, change_spend: 10]")

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "wip"}, calls: @halt},
        %{write: %{"lib/a.ex" => "more"}, calls: @halt},
        %{write: %{"lib/a.ex" => "most"}, calls: @halt},
        %{write: %{"lib/a.ex" => "done"}}
      ])

    overflows = events(loop, "overflow")
    assert Enum.map(overflows, & &1.data["outcome"]) == ["continue", "continue", "choose"]
    assert Enum.all?(overflows, &(&1.data["kind"] == "hard"))

    assert length(ScriptedAgent.requests(script)) == 3
    assert [_fourth] = ScriptedAgent.left(script)

    [run] = runs(loop)
    assert run.state == :waiting
    assert run.ask =~ "overflow: choose continue, split or rewrite for task 1.1"
  end

  @tag scenario: "coding-loop/FR-377/S3"
  test "a halted session that moved no line asks", %{dir: dir} do
    root = root!(dir)

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{calls: @halt},
        %{write: %{"lib/a.ex" => "done"}}
      ])

    assert [%{data: overflow}] = events(loop, "overflow")
    assert overflow["outcome"] == "choose"
    assert overflow["reason"] =~ "moved no line"
    assert length(ScriptedAgent.requests(script)) == 1

    [run] = runs(loop)
    assert run.state == :waiting
  end

  @tag scenario: "coding-loop/FR-377/S4"
  test "blocking findings on the kept tree do not stop the continue", %{dir: dir} do
    root = root!(dir, "[session_tokens: 220_000, soft_share: 0.8, repairs: 1]")
    red = Map.new(~w(lib/a.ex lib/b.ex lib/c.ex), &{&1, "RED"})
    done = Map.new(red, fn {path, _} -> {path, "done"} end)

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [
        %{write: red, calls: @halt},
        %{write: done}
      ])

    assert [%{data: overflow}] = events(loop, "overflow")
    assert overflow["outcome"] == "continue"

    [first, second] = ScriptedAgent.requests(script)
    assert first.halted
    assert second.resume == nil
    refute second.session == first.session
  end

  @spend "[session_tokens: 100_000, session_spend: 2, repairs: 1]"
  @over List.duplicate(%{input: 90_000, output: 0}, 5)

  @tag scenario: "coding-loop/FR-377/S5"
  test "a spend halt that moved the tree continues in a fresh session", %{dir: dir} do
    root = root!(dir, @spend)

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "wip"}, calls: @over},
        %{write: %{"lib/b.ex" => "done"}}
      ])

    assert [%{data: overflow}] = events(loop, "overflow")
    assert overflow["kind"] == "total"
    assert overflow["outcome"] == "continue"

    [first, second] = ScriptedAgent.requests(script)
    assert first.halted
    refute second.halted
    assert second.resume == nil
    refute second.session == first.session

    [run] = runs(loop)
    assert run.state == :converged
  end

  @tag scenario: "coding-loop/FR-377/S6"
  test "a spend halt that moved no line parks blocked", %{dir: dir} do
    root = root!(dir, @spend)

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{calls: @over},
        %{write: %{"lib/a.ex" => "done"}}
      ])

    assert [%{data: overflow}] = events(loop, "overflow")
    assert overflow["kind"] == "total"
    assert overflow["outcome"] == "blocked"
    assert length(ScriptedAgent.requests(script)) == 1

    [run] = runs(loop)
    assert run.state == :waiting
    assert run.ask =~ "blocked: task 1.1: "
    assert run.ask =~ "270000"
    assert run.ask =~ "200000"
  end
end
