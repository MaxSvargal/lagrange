defmodule Mix.Tasks.Gatehouse.Lane.NewTest do
  # protects: verification/FR-1352, a new lane appends the seconds of each setup stage
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.LaneNew

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp checkout(dir) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "mix"), "#!/bin/sh\nexit 0\n")
    File.chmod!(Path.join(bin, "mix"), 0o755)

    main = Path.join(dir, "repo")
    config(main, [])
    put(main, "mix.exs", "")
    put(main, "mix.lock", "%{}\n")
    git_init(main)
    commit(main, "init")
    File.mkdir_p!(Path.join(main, "_build/test/lib/a/ebin"))
    File.mkdir_p!(Path.join(main, "deps/a"))

    {main, [{"PATH", bin <> ":" <> System.get_env("PATH")}]}
  end

  @tag subject: "verification/FR-1352/S1"
  test "a new lane records each stage", %{tmp_dir: dir} do
    {main, env} = checkout(dir)

    assert {:ok, _path} = LaneNew.create(main, "l1", dir: Path.join(dir, "wt/l1"), env: env)

    assert [%{"data" => data}] = Gatehouse.Events.read(main, kind: "lane_setup", with_test: true)
    assert %{"lane" => "l1", "warm" => true, "total_s" => total} = data
    stages = Enum.map(~w(worktree_s copy_s hook_s), &data[&1])
    assert Enum.all?(stages, &is_number/1)
    assert_in_delta Enum.sum(stages), total, 0.01
  end
end
