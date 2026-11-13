# protects: coding-loop/FR-377 a note-less halt at the context budget continues once in a fresh session
defmodule Lagrange.Loop.OverflowContinueTest do
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.Test.ScriptedAgent

  @budget "[session_tokens: 220_000, soft_share: 0.8]"

  defp root!(dir),
    do: repo!(dir, %{"c" => %{tasks: tasks(["1.1 Build the lot"])}}, config: @budget)

  @tag scenario: "coding-loop/FR-377/S1"
  test "the first note-less halt at the budget continues in a fresh session", %{dir: dir} do
    root = root!(dir)
    test = self()

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "wip"}, calls: [100_000, 230_000, 240_000]},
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
  test "the second note-less halt of the task parks choose", %{dir: dir} do
    root = root!(dir)

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "wip"}, calls: [100_000, 230_000, 240_000]},
        %{write: %{"lib/a.ex" => "more"}, calls: [100_000, 230_000, 240_000]},
        %{write: %{"lib/a.ex" => "done"}}
      ])

    assert [first, second] = events(loop, "overflow")
    assert first.data["outcome"] == "continue"
    assert second.data["kind"] == "hard"
    assert second.data["outcome"] == "choose"

    assert length(ScriptedAgent.requests(script)) == 2
    assert [_third] = ScriptedAgent.left(script)

    [run] = runs(loop)
    assert run.state == :waiting
    assert run.ask =~ "overflow: choose continue, split or rewrite for task 1.1"
  end
end
