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
end
