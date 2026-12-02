defmodule Gatehouse.PassedWorktreesTest do
  @moduledoc "A pass recorded in one worktree counts in the others of its repository (`testing/FR-1411`)."
  use ExUnit.Case, async: true
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  alias Gatehouse.{Gates, PassImport}

  setup %{tmp_dir: tmp} do
    main = Path.join(tmp, "main")
    lane = Path.join(tmp, "lane")
    File.mkdir_p!(main)
    git = &System.cmd("git", ["-c", "user.email=t@t", "-c", "user.name=T" | &1], cd: main)
    File.write!(Path.join(main, ".gitignore"), "_build/\n")
    File.write!(Path.join(main, "a.txt"), "a\n")
    for args <- [~w(init -b main -q), ~w(add -A), ~w(commit -q -m a)], do: {_, 0} = git.(args)
    {_, 0} = git.(["worktree", "add", "-q", "-b", "lane", lane])
    {head, 0} = git.(~w(rev-parse HEAD))
    {tree, 0} = git.(~w(rev-parse HEAD^{tree}))
    %{main: main, lane: lane, head: String.trim(head), tree: String.trim(tree)}
  end

  defp record(lane, row) do
    File.mkdir_p!(Path.join(lane, "_build"))
    File.write!(Gates.ledger("prepush", lane), row)
  end

  defp real(path),
    do: path |> then(&System.cmd("pwd", ["-P"], cd: &1)) |> elem(0) |> String.trim()

  @tag scenario: "testing/FR-1411/S1"
  test "a lane's pass lets the main checkout push", ctx do
    record(ctx.lane, "prepush\t#{ctx.head}\t#{ctx.tree}\n")

    refute Gates.passed?("prepush", ctx.head, ctx.main)
    assert {:ok, worktree} = PassImport.sibling("prepush", ctx.head, ctx.main)
    assert real(worktree) == real(ctx.lane)
  end

  @tag scenario: "testing/FR-1411/S2"
  test "a sibling row of another tree does not count", ctx do
    record(ctx.lane, "prepush\t#{ctx.head}\t#{String.duplicate("d", 40)}\n")

    assert {:error, message} = PassImport.sibling("prepush", ctx.head, ctx.main)
    assert message =~ "another tree"
  end

  test "no sibling row is no pass, and a dirty checkout reads no sibling", ctx do
    assert {:error, nil} = PassImport.sibling("prepush", ctx.head, ctx.main)

    record(ctx.lane, "prepush\t#{ctx.head}\t#{ctx.tree}\n")
    File.write!(Path.join(ctx.main, "a.txt"), "changed\n")
    assert {:error, nil} = PassImport.sibling("prepush", ctx.head, ctx.main)
  end
end
