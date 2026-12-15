defmodule Lagrange.Loop.CarriedStartTest do
  # protects: coding-loop/FR-10158 a landed commit carrying an open task starts the run, its prompt naming the commit.
  # protects: coding-loop/FR-10159 a hand-back that conflicts with main starts the run from the hand-back.
  use Lagrange.Loop.Case, async: true

  @pre [validate: &__MODULE__.valid/2]

  def valid(_root, _change), do: :ok

  defp origin!(dir, root) do
    origin = Path.join(dir, "origin.git")
    git!(dir, ["init", "-q", "--bare", "-b", "main", origin])
    git!(root, ["remote", "add", "origin", origin])
    git!(root, ["push", "-q", "-u", "origin", "main"])
  end

  defp save!(root, path, body, message) do
    write!(root, path, body)
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", message])
    git!(root, ["rev-parse", "HEAD"]) |> String.trim()
  end

  @tag scenario: "coding-loop/FR-10158/S3"
  test "a partial commit on main carrying an open task starts the run and names it", %{dir: dir} do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    origin!(dir, root)
    sha = save!(root, "lib/a.ex", "a", "c 1.1: part of it (partial)\n\nChange: c\nTask: 1.1")
    git!(root, ["push", "-q", "origin", "main"])

    {{:ok, _, _}, script} =
      run_loop(root, ["c"], [%{write: %{"lib/b.ex" => "b"}}], preflight: @pre, env: %{})

    assert [first | _] = ScriptedAgent.requests(script)
    assert first.prompt =~ String.slice(sha, 0, 12)
    assert first.prompt =~ "finish that task"
  end

  @tag scenario: "coding-loop/FR-10159/S2"
  test "a hand-back that conflicts with main is where the run starts", %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}},
        config: "[standing: [base_moved: :merge]]"
      )

    origin!(dir, root)
    git!(root, ["checkout", "-q", "-b", "lane/c-1"])
    head = save!(root, "lib/app.ex", "handback\n", "Hand-back\n\nChange: c")
    git!(root, ["push", "-q", "origin", "lane/c-1"])
    git!(root, ["checkout", "-q", "main"])
    git!(root, ["branch", "-q", "-D", "lane/c-1"])
    save!(root, "lib/app.ex", "main\n", "Main moves on")
    git!(root, ["push", "-q", "origin", "main"])

    merge = fn r ->
      write!(r.cwd, "lib/app.ex", "both\n")
      git!(r.cwd, ["add", "-A"])
      git!(r.cwd, ["commit", "-q", "--no-edit"])
    end

    steps = [%{run: merge}, %{write: %{"lib/b.ex" => "b"}}]
    {{:ok, :converged, loop}, script} = run_loop(root, ["c"], steps, preflight: @pre, env: %{})

    prompts = Enum.map_join(ScriptedAgent.requests(script), "\n", & &1.prompt)
    assert prompts =~ "continues the hand-back lane/c-1"
    [%{data: %{"branches" => %{"c" => branch}}}] = events(loop, "loop_started")
    assert {:ok, _} = git(root, ["merge-base", "--is-ancestor", head, branch])
  end
end
