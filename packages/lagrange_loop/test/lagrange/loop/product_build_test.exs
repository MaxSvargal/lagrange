defmodule Lagrange.Loop.ProductBuildTest do
  # protects: coding-loop/FR-1962 the watch builds its checkout once per tree
  # before it reads state, and on a red build alerts and holds: until the
  # tree moves on a compiler error, for build_retry on a transport failure.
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
        ProductBuild.ensure(root, cmd: counting({out, 1}), now: ~U[2099-01-01 00:00:00Z])
      end)

    assert [_, _] = String.split(log, "\n", trim: true)
    assert log =~ "builds again when the tree moves"
    assert_received {:built, _, _}
    refute_received {:built, _, _}
  end

  @transport [
    {"prerequisites",
     "lagrange-mix: fetching main\nerror: 6f0f7675b: Repository lacks these prerequisite commits\n"},
    {"seat", "lagrange-mix: the check seat on 178 waits for a seat\n"},
    {"ssh", "ssh: connect to host 178 port 22: Connection refused\n"},
    {"silent exit", "lagrange-mix: forwarding\n"}
  ]

  for {name, out} <- @transport do
    @tag scenario: "coding-loop/FR-1962/S3"
    test "a #{name} failure holds, then builds again after build_retry", %{dir: dir} do
      root = repo!(dir, %{})
      t0 = ~U[2026-12-06 06:42:00Z]
      cmd = counting({unquote(out), 1})

      log =
        ExUnit.CaptureIO.capture_io(:stderr, fn ->
          assert ProductBuild.ensure(root, cmd: cmd, now: t0) == :held
          assert ProductBuild.ensure(root, cmd: cmd, now: DateTime.add(t0, 299)) == :held
        end)

      assert_received {:built, _, _}
      refute_received {:built, _, _}
      assert [_, second] = String.split(log, "\n", trim: true)
      assert second =~ "it builds again at 2026-12-06T06:47:00Z"

      ExUnit.CaptureIO.capture_io(:stderr, fn ->
        assert ProductBuild.ensure(root, cmd: cmd, now: DateTime.add(t0, 300)) == :held
      end)

      assert_received {:built, _, _}
      assert [_] = for(i <- Inbox.items(root), i.kind == "build", do: i)

      assert ProductBuild.ensure(root, cmd: counting({"", 0}), now: DateTime.add(t0, 600)) ==
               :ok

      assert for(i <- Inbox.items(root), i.kind == "build", do: i) == []
    end
  end
end
