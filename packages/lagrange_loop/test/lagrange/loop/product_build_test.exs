defmodule Lagrange.Loop.ProductBuildTest do
  # protects: coding-loop/FR-1962 the watch builds its checkout once per tree
  # before it reads state, and on a red build alerts and holds.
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
end
