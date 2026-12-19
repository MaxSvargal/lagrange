# protects: coding-loop/FR-10392 a loop landing refuses only the reds its base lacks, coding-loop/FR-10393 follow never moves the local base back over an unpushed merge
defmodule Lagrange.Loop.LandBaseRedTest do
  use ExUnit.Case, async: true

  alias Lagrange.Loop.Land

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    origin = Path.join(dir, "origin.git")
    root = Path.join(dir, "root")
    git!(dir, ["init", "-q", "--bare", "-b", "main", origin])
    git!(dir, ["clone", "-q", origin, root])
    write(root, "mix.exs", "defmodule P.MixProject, do: nil\n")
    write(root, "lib/old.ex", "defmodule Old do\n  # RED\nend\n")
    git!(root, ["add", "-A"])
    git!(root, ["commit", "-q", "-m", "Start with a red the base has"])
    git!(root, ["push", "-q", "origin", "main"])
    git!(root, ["switch", "-q", "--detach"])

    wt = Path.join(dir, "wt")
    git!(root, ["worktree", "add", "-q", "-b", "loop/c/x", wt, "main"])

    mix = Path.join(dir, "bin/mix")

    write(dir, "bin/mix", """
    #!/usr/bin/env bash
    red=$(git grep -l RED -- 'lib/*.ex')
    [ -z "$red" ] && exit 0
    for f in $red; do echo "[W] a red line"; echo "  $f:2:3 #(Mod)"; done
    exit 1
    """)

    File.chmod!(mix, 0o755)
    {:ok, root: root, wt: wt, mix: mix, origin: origin}
  end

  defp write(dir, file, body) do
    File.mkdir_p!(Path.dirname(Path.join(dir, file)))
    File.write!(Path.join(dir, file), body)
  end

  defp commit(dir, file, body) do
    write(dir, file, body)
    git!(dir, ["add", "-A"])
    git!(dir, ["commit", "-q", "-m", "Add #{file}"])
  end

  defp land(ctx, opts \\ []) do
    Gatehouse.Config.with_scoped(:mix, ctx.mix, fn ->
      Land.land(ctx.root, ctx.wt, "loop/c/x", "main", [subject: "c"] ++ opts)
    end)
  end

  @tag scenario: "coding-loop/FR-10392/S1"
  test "a branch green on its own lands on a base red outside its diff", ctx do
    commit(ctx.wt, "lib/a.ex", "defmodule A, do: nil\n")
    assert {:ok, m} = land(ctx)
    assert git!(ctx.root, ["rev-parse", "refs/heads/main"]) == m
  end

  @tag scenario: "coding-loop/FR-10392/S3"
  test "a red inside the diff refuses with its file, and main stays", ctx do
    commit(ctx.wt, "lib/a.ex", "defmodule A do\n  # RED\nend\n")
    base = git!(ctx.root, ["rev-parse", "refs/heads/main"])

    assert {:error, :gate, [%{step: "static", file: "lib/a.ex", line: 2}]} = land(ctx)
    assert git!(ctx.root, ["rev-parse", "refs/heads/main"]) == base
  end

  @tag scenario: "coding-loop/FR-10393/S1"
  test "follow keeps a local main ahead of origin, and the next landing pushes both merges",
       ctx do
    commit(ctx.wt, "lib/a.ex", "defmodule A, do: nil\n")
    assert {:ok, unpushed} = land(ctx)

    assert :ok = Land.follow(ctx.root, "main", :main)
    assert git!(ctx.root, ["rev-parse", "refs/heads/main"]) == unpushed

    git!(ctx.wt, ["reset", "-q", "--hard", unpushed])
    commit(ctx.wt, "b.txt", "b\n")
    assert {:ok, m} = land(ctx, push: :main)
    assert git!(ctx.origin, ["rev-parse", "main"]) == m
    assert {_, 0} = System.cmd("git", ["merge-base", "--is-ancestor", unpushed, m], cd: ctx.root)
  end

  defp git!(dir, args) do
    {out, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true)
    String.trim(out)
  end
end
