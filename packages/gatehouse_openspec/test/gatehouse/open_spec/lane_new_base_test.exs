defmodule Gatehouse.OpenSpec.LaneNewBaseTest do
  # protects: verification/FR-1186 - a lane is cut from the base's upstream
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.LaneNew

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    stub = Path.join(bin, "mix")
    File.write!(stub, "#!/usr/bin/env bash\nexit 0\n")
    File.chmod!(stub, 0o755)

    main = Path.join(dir, "repo")
    config(main, [])
    put(main, "mix.exs", "")
    put(main, "mix.lock", "%{}\n")
    git_init(main)
    commit(main, "init")

    env = [{"PATH", bin <> ":" <> System.get_env("PATH")}]
    {:ok, dir: dir, main: main, env: env, wt: Path.join(dir, "wt/one")}
  end

  defp rev(root, ref) do
    {out, 0} = System.cmd("git", ["-C", root, "rev-parse", ref])
    String.trim(out)
  end

  @tag scenario: "verification/FR-1186/S1"
  test "a local main behind its upstream: the lane starts at the upstream", ctx do
    origin = Path.join(ctx.dir, "origin.git")
    git(ctx.dir, ~w(init -q --bare -b main #{origin}))
    git(ctx.main, ["remote", "add", "origin", origin])
    put(ctx.main, "later.txt", "later")
    commit(ctx.main, "later")
    git(ctx.main, ~w(push -q -u origin main))
    upstream = rev(ctx.main, "HEAD")
    git(ctx.main, ~w(reset -q --hard HEAD~1))
    refute rev(ctx.main, "main") == upstream

    assert {:ok, path} = LaneNew.create(ctx.main, "one", dir: ctx.wt, env: ctx.env)
    assert rev(path, "HEAD") == upstream
  end

  @tag scenario: "verification/FR-1186/S2"
  test "a base with no upstream: the lane starts at the local base", ctx do
    assert {:ok, path} = LaneNew.create(ctx.main, "one", dir: ctx.wt, env: ctx.env)
    assert rev(path, "HEAD") == rev(ctx.main, "main")
  end
end
