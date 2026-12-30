defmodule Gatehouse.OpenSpec.LaneNewPoolTest do
  # protects: coding-loop/FR-446 a lane takes its build from the host's warm build of the base in place of the invoking checkout's; coding-loop/FR-10011 a lane started from the hand-back that carries its change starts at that lane's tip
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
    put(main, ".gitignore", "deps/\n_build/\n")
    git_init(main)
    commit(main, "init")
    put(main, "_build/test/marker", "built")

    env = [{"PATH", bin <> ":" <> System.get_env("PATH")}]
    {:ok, dir: dir, main: main, env: env, wt: Path.join(dir, "wt/one")}
  end

  defmodule PoolSection do
    @moduledoc false
    @behaviour Gatehouse.Config.Section

    @impl true
    def key, do: :pool

    @impl true
    def validate(section), do: section

    @impl true
    def lane_build(_root, dir) do
      File.mkdir_p!(Path.join(dir, "_build/test"))
      File.write!(Path.join(dir, "_build/test/pooled"), "base")
      true
    end
  end

  defp git!(root, args) do
    {out, 0} = System.cmd("git", ["-C", root | args], stderr_to_stdout: true)
    String.trim(out)
  end

  test "a section that keeps the warm build gives the lane its build, not the checkout", ctx do
    put(ctx.main, ".gatehouse.exs", "[extensions: [#{inspect(PoolSection)}]]")
    commit(ctx.main, "section")

    assert {:ok, path} = LaneNew.create(ctx.main, "one", base: "local", dir: ctx.wt, env: ctx.env)
    assert File.read!(Path.join(path, "_build/test/pooled")) == "base"
    refute File.exists?(Path.join(path, "_build/test/marker"))
  end

  test "without such a section the lane clones the checkout's build", ctx do
    assert {:ok, path} = LaneNew.create(ctx.main, "one", base: "local", dir: ctx.wt, env: ctx.env)
    assert File.read!(Path.join(path, "_build/test/marker")) == "built"
  end

  test "a lane started from the hand-back that carries its change starts at that lane's tip",
       ctx do
    origin = Path.join(ctx.dir, "origin.git")
    {_, 0} = System.cmd("git", ["init", "-q", "--bare", "-b", "main", origin])
    git!(ctx.main, ["remote", "add", "origin", origin])
    git!(ctx.main, ["push", "-q", "-u", "origin", "main"])
    git!(ctx.main, ["switch", "-q", "-c", "lane/prev"])
    put(ctx.main, "work.txt", "first half")
    git!(ctx.main, ["add", "-A"])
    git!(ctx.main, ["commit", "-q", "-m", "First half\n\nChange: c"])
    git!(ctx.main, ["push", "-q", "origin", "lane/prev"])
    tip = git!(ctx.main, ["rev-parse", "HEAD"])
    git!(ctx.main, ["switch", "-q", "main"])
    git!(ctx.main, ["fetch", "-q", "origin"])

    assert {:ok, path} =
             LaneNew.create(ctx.main, "next",
               base: "origin/lane/prev",
               dir: ctx.wt,
               env: ctx.env,
               change: "c"
             )

    assert git!(path, ["rev-parse", "HEAD"]) == tip
  end
end
