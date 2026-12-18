# protects: gates/FR-1992 a loop landing runs the static steps on the rebased head and refuses a red one
defmodule Lagrange.Loop.LandStaticTest do
  use ExUnit.Case, async: true

  alias Lagrange.Loop.Land

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    root = Path.join(dir, "root")
    git!(dir, ["init", "-q", "-b", "main", root])
    File.write!(Path.join(root, "mix.exs"), "defmodule P.MixProject, do: nil\n")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "Start"])
    git!(root, ["switch", "-q", "--detach"])

    wt = Path.join(dir, "wt")
    git!(root, ["worktree", "add", "-q", "-b", "loop/c/x", wt, "main"])
    {:ok, root: root, wt: wt}
  end

  defp commit(wt, file, body) do
    File.mkdir_p!(Path.dirname(Path.join(wt, file)))
    File.write!(Path.join(wt, file), body)
    git!(wt, ["add", "-A"])
    git!(wt, ["commit", "-q", "-m", "Add #{file}"])
  end

  defp land(ctx),
    do:
      Gatehouse.Config.with_scoped(:mix, "true", fn ->
        Land.land(ctx.root, ctx.wt, "loop/c/x", "main", subject: "c")
      end)

  @tag scenario: "gates/FR-1992/S2"
  test "a fixture that does not parse stops the landing and main stays", ctx do
    commit(ctx.wt, "test/fixtures/items.exs", "check(for x <- [1], do: %{}, x)\n)\n")
    base = git!(ctx.root, ["rev-parse", "refs/heads/main"])

    assert {:error, :gate, [finding]} = land(ctx)
    assert finding.step == "static"
    assert finding.message =~ "test/fixtures/items.exs"
    assert git!(ctx.root, ["rev-parse", "refs/heads/main"]) == base
  end

  test "a tree that parses and passes the steps lands", ctx do
    commit(ctx.wt, "lib/a.ex", "defmodule A, do: nil\n")
    assert {:ok, m} = land(ctx)
    assert git!(ctx.root, ["rev-parse", "refs/heads/main"]) == m
  end

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    String.trim(out)
  end
end
