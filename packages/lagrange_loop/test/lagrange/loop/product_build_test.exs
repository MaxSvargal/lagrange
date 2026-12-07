defmodule Lagrange.Loop.ProductBuildTest do
  # protects: coding-loop/FR-1962 the watch builds its checkout once per tree
  # before it reads state, and on a red build alerts and holds: until the
  # tree moves on a compiler error, for one tick on a build that did not finish.
  use Lagrange.Loop.Case, async: false, reason: "captures the standard error of the whole VM"

  alias Lagrange.Loop.{Inbox, ProductBuild}

  defp counting(result) do
    test = self()

    fn args, dir ->
      send(test, {:built, args, dir})
      result
    end
  end

  @tag scenario: "coding-loop/FR-1962/S2"
  test "a green tree builds once and ticks", %{dir: dir} do
    root = repo!(dir, %{})

    assert ProductBuild.ensure(root, cmd: counting({"", 0})) == :ok
    assert_received {:built, ["compile"], ^root}
    assert ProductBuild.ensure(root, cmd: counting({"", 0})) == :ok
    refute_received {:built, _, _}
  end

  @tag scenario: "coding-loop/FR-1962/S2"
  test "a red build alerts with its last error line and holds until the tree moves", %{dir: dir} do
    root = repo!(dir, %{})
    out = "Compiling 3 files (.ex)\n** (CompileError) lib/a.ex:1: undefined function x/0\nmore\n"

    ExUnit.CaptureIO.capture_io(:stderr, fn ->
      assert ProductBuild.ensure(root, cmd: counting({out, 1})) == :held
      assert ProductBuild.ensure(root, cmd: counting({out, 1})) == :held
    end)

    assert_received {:built, _, _}
    refute_received {:built, _, _}
    assert [item] = for(i <- Inbox.items(root), i.kind == "build", do: i)
    assert item.reason =~ "exited 1: ** (CompileError) lib/a.ex:1: undefined function x/0"

    write!(root, "lib/a.ex", "fixed")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "fix"])

    assert ProductBuild.ensure(root, cmd: counting({"", 0})) == :ok
    assert for(i <- Inbox.items(root), i.kind == "build", do: i) == []
  end

  @tag scenario: "coding-loop/FR-1962/S2"
  test "each tick held on a compiler error logs that it waits for the tree", %{dir: dir} do
    root = repo!(dir, %{})
    out = "== Compilation error in file lib/a.ex ==\n** (CompileError) lib/a.ex:1\n"

    log =
      ExUnit.CaptureIO.capture_io(:stderr, fn ->
        ProductBuild.ensure(root, cmd: counting({out, 1}))
        ProductBuild.ensure(root, cmd: counting({out, 1}))
      end)

    assert [_, _] = String.split(log, "\n", trim: true)
    assert log =~ "builds again when the tree moves"
    assert_received {:built, _, _}
    refute_received {:built, _, _}
  end

  @wall "lane-gate: seat 2 of resher ran over its wall time of 3600 s; stopped"

  @unfinished [
    {"wall time", "lagrange-mix: compile on seat 2\n#{@wall}\n", 124, @wall},
    {"wall time after a compiler line", "== Compilation error in file lib/a.ex ==\n#{@wall}\n",
     124, @wall},
    {"no free seat", "lane-gate: no free seat of resher\n", 75, "no free seat"},
    {"prerequisites", "error: 6f0f7675b: Repository lacks these prerequisite commits\n", 1,
     "lacks these prerequisite commits"},
    {"ssh", "ssh: connect to host 178 port 22: Connection refused\n", 255, "Connection refused"},
    {"silent exit", "lagrange-mix: forwarding\n", 1, "lagrange-mix: forwarding"}
  ]

  for {name, out, status, line} <- @unfinished do
    @tag scenario: "coding-loop/FR-1962/S3"
    test "a #{name} build is built again at the next tick", %{dir: dir} do
      root = repo!(dir, %{})
      cmd = counting({unquote(out), unquote(status)})

      log =
        ExUnit.CaptureIO.capture_io(:stderr, fn ->
          assert ProductBuild.ensure(root, cmd: cmd) == :held
          assert ProductBuild.ensure(root, cmd: cmd) == :held
        end)

      assert_received {:built, _, _}
      assert_received {:built, _, _}
      assert [first, second] = String.split(log, "\n", trim: true)
      assert first =~ "builds again at the next tick"
      assert second =~ "builds again at the next tick"
      assert [item] = for(i <- Inbox.items(root), i.kind == "build", do: i)
      assert item.reason =~ unquote(line)

      assert ProductBuild.ensure(root, cmd: counting({"", 0})) == :ok
      assert for(i <- Inbox.items(root), i.kind == "build", do: i) == []
    end
  end
end
