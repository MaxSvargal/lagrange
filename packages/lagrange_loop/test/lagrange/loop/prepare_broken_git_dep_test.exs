# protects: coding-loop/FR-1599 a slot prepare whose deps.get fails on a git dependency checkout that is no git directory removes it and fetches once more, naming it when that fails too
defmodule Lagrange.Loop.PrepareBrokenGitDepTest do
  @moduledoc """
  On host 217 on 2026-12-04 loop 38f34c70 ended at its slot prepare: the
  slot's `deps/ash_sandbox` held a `.git` copied short, and `deps.get` failed
  with "fatal: not in a git directory".
  """
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag :capture_log

  alias Lagrange.Loop.Worktree

  @lock ~s(%{\n  "ash_sandbox": {:git, "https://example.invalid/ash_sandbox.git", "0123456789abcdef0123456789abcdef01234567", []},\n  "whole": {:git, "https://example.invalid/whole.git", "0123456789abcdef0123456789abcdef01234567", []},\n  "dep_a": {:hex, :dep_a, "1.0.0"},\n}\n)

  setup %{tmp_dir: dir} do
    path = Path.join(dir, "slot")
    File.mkdir_p!(Path.join([path, "deps", "ash_sandbox", ".git"]))
    File.write!(Path.join([path, "deps", "ash_sandbox", ".git", "config"]), "[core]\n")
    whole = Path.join([path, "deps", "whole"])
    File.mkdir_p!(whole)
    {_, 0} = System.cmd("git", ["init", "-q", whole])
    File.write!(Path.join(path, "mix.lock"), @lock)
    {:ok, path: path, broken: Path.join([path, "deps", "ash_sandbox"]), whole: whole}
  end

  # A `mix` whose `deps.get` fails while `deps/ash_sandbox` is there, or always with `always: true`.
  defp cmd(test, broken, always \\ false) do
    fn ["mix" | args], _dir, _env ->
      send(test, {:mix, args})

      if args == ["deps.get"] and (always or File.exists?(broken)),
        do: {"* Updating ash_sandbox\nfatal: not in a git directory\n", 1},
        else: {"", 0}
    end
  end

  defp ran do
    receive do
      {:mix, args} -> [args | ran()]
    after
      0 -> []
    end
  end

  test "the broken checkout is removed and deps.get runs once more", ctx do
    assert :ok = Worktree.prepare(ctx.path, cmd: cmd(self(), ctx.broken))

    refute File.exists?(ctx.broken)
    assert File.dir?(Path.join(ctx.whole, ".git"))
    assert ran() == [["deps.get"], ["deps.get"], ["compile"], ["gatehouse.githooks"]]
  end

  test "a second failure names the dependency it removed", ctx do
    assert {:error, {:prepare, "deps.get", out}} =
             Worktree.prepare(ctx.path, cmd: cmd(self(), ctx.broken, true))

    assert out =~ "ash_sandbox"
    refute out =~ "whole"
    assert ran() == [["deps.get"], ["deps.get"]]
  end
end
