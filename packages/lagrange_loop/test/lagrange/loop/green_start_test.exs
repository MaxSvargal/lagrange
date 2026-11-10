defmodule Lagrange.Loop.GreenStartTest do
  # protects: coding-loop/FR-261 a loop on main starts from origin/green and
  # proves nothing; a given base or a change edited on main keeps the base.
  use Lagrange.Loop.Case, async: false

  import ExUnit.CaptureIO

  alias Lagrange.Loop.Git

  @pre [validate: &__MODULE__.valid/2, prepare: false]

  def valid(_root, _change), do: :ok

  def finish(_dir) do
    send(self(), :base_finish)
    %{passed: true, findings: []}
  end

  defp ahead_of_green(dir) do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}}, files: %{"lib/old.ex" => "RED"})
    git!(root, ["update-ref", "refs/remotes/origin/green", "main"])
    write!(root, "lib/next.ex", "next")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "next"])
    root
  end

  defp start(root, opts) do
    capture_io(fn ->
      assert {{:ok, _, _}, _} =
               run_loop(
                 root,
                 ["c"],
                 [%{write: %{"lib/a.ex" => "a"}}],
                 [preflight: @pre ++ [finish: &__MODULE__.finish/1], env: %{}] ++ opts
               )
    end)
  end

  @tag scenario: "coding-loop/FR-261/S1"
  test "a loop on main starts from green and proves nothing", %{dir: dir} do
    root = ahead_of_green(dir)

    for opts <- [[], [base: "main"]] do
      assert start(root, opts) =~ "base origin/green already proven by green; finish gate skipped"
      refute_received :base_finish
    end
  end

  @tag scenario: "coding-loop/FR-261/S1"
  test "a base given as a commit keeps it and proves it", %{dir: dir} do
    root = ahead_of_green(dir)

    refute start(root, base: Git.commit(root, "main")) =~ "finish gate skipped"
    assert_received :base_finish
  end

  @tag scenario: "coding-loop/FR-261/S1"
  test "a change edited on main after green keeps main", %{dir: dir} do
    root = ahead_of_green(dir)
    write!(root, "openspec/changes/c/notes.md", "edited")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "edit c"])

    refute start(root, []) =~ "finish gate skipped"
    assert_received :base_finish
  end

  defp two_tasks_ahead_of_green(dir) do
    root =
      repo!(dir, %{
        "c" => %{tasks: "## 2. Work\n\n- [ ] 2.1 Edit `lib/a.ex`\n- [ ] 2.2 Edit `lib/b.ex`\n"}
      })

    git!(root, ["update-ref", "refs/remotes/origin/green", "main"])
    land!(root, "lib/next.ex", "next")
    root
  end

  defp land!(root, path, body) do
    write!(root, path, body)
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "land #{path}"])
    git!(root, ["rev-parse", "HEAD"])
  end

  defp seen(test, moved) do
    [
      %{write: %{"lib/a.ex" => "a"}, run: fn _ -> moved.() end},
      %{
        write: %{"lib/b.ex" => "b"},
        run: fn r ->
          send(
            test,
            {:seen,
             Enum.filter(~w(lib/next.ex lib/landed.ex), &File.exists?(Path.join(r.cwd, &1)))}
          )
        end
      }
    ]
  end

  @tag scenario: "coding-loop/FR-261/S2"
  test "a loop started from green brings no unproven main before a turn", %{dir: dir} do
    root = two_tasks_ahead_of_green(dir)
    steps = seen(self(), fn -> land!(root, "lib/landed.ex", "landed") end)

    {{:ok, :converged, loop}, _script} = run_loop(root, ["c"], steps)

    assert_received {:seen, []}
    assert events(loop, "base_merged") == []
  end

  @tag scenario: "coding-loop/FR-261/S2"
  test "a loop started from green brings green once it moves", %{dir: dir} do
    root = two_tasks_ahead_of_green(dir)

    moved = fn ->
      landed = land!(root, "lib/landed.ex", "landed")
      git!(root, ["update-ref", "refs/remotes/origin/green", landed])
    end

    {{:ok, :converged, loop}, _script} = run_loop(root, ["c"], seen(self(), moved))

    assert_received {:seen, ["lib/next.ex", "lib/landed.ex"]}
    assert [merged] = events(loop, "base_merged")
    assert merged.data["base"] == "origin/green"
  end
end
