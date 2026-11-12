# protects: coding-loop/FR-287 a restarted unit resumes the task's session
defmodule Lagrange.Loop.RestartSessionTest do
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.Store.Loop

  @tag scenario: "coding-loop/FR-287/S1"
  test "exit 75 after a turn resumes the task's session", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 Build the lot"])}})
    {:ok, once} = Agent.start_link(fn -> true end)

    check = fn wt, _gate, _base, _opts ->
      wip? = File.read(Path.join(wt, "lib/a.ex")) == {:ok, "wip"}

      if wip? and Agent.get_and_update(once, &{&1, false}),
        do: %{passed: false, findings: [], failing: [], environment: :heavy_run},
        else: check(wt)
    end

    script =
      ScriptedAgent.start([%{write: %{"lib/a.ex" => "wip"}}, %{write: %{"lib/a.ex" => "a"}}])

    opts = [check: check, script: script]

    assert catch_exit(restart(root, nil, opts)) == {:shutdown, 75}
    [loop] = Loop |> Ash.Query.for_read(:in_repo, %{repo_root: root}) |> Ash.read!()

    assert {:ok, :converged, _} = restart(root, loop, opts)

    [first, again] = ScriptedAgent.requests(script)
    assert first.resume == nil
    assert is_binary(again.resume)
    assert again.resume =~ ~r/^session-\d+-1$/
    assert [run] = runs(loop)
    assert run.state == :converged
  end

  defp restart(root, loop, opts) do
    {result, _} =
      run_loop(root, ["c"], [],
        loop: loop,
        check: opts[:check],
        agent_opts: [script: opts[:script]]
      )

    result
  end
end
