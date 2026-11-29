defmodule Gatehouse.OpenSpec.LandReadyTest do
  # protects: coding-loop/FR-832 a lane, train or loop worktree is ready after it is made and after a merge that moves mix.lock
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Land

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @mismatch """
  Unchecked dependencies for environment test:
  * ash (Hex package)
    lock mismatch: the dependency is out of date. To fetch locked version run "mix deps.get"
  ** (Mix) Can't continue due to errors on dependencies
  """

  # A base whose `mix.lock` names ash 3.37.2, and lane `a` off it whose one
  # commit changes `file`.
  setup %{tmp_dir: dir} do
    main = Path.join(dir, "repo")
    put(main, "mix.lock", ~s|%{"ash": {:hex, :ash, "3.37.2"}}\n|)
    git_init(main)
    commit(main, "init")

    lane = Path.join([dir, "wt", "a"])
    git(main, ["worktree", "add", "-q", "-b", "lane/a", lane, "main"])
    {:ok, main: main, lane: lane}
  end

  defp change!(lane, file, text) do
    put(lane, file, text)
    commit(lane, "Change " <> file)
  end

  # The command seam: each `mix` call goes to the test; `deps.loadpaths`
  # fails with the lock mismatch until a `deps.get` ran, which `fetch`
  # answers.
  defp mix_stub(fetch) do
    test = self()

    fn ["mix" | args], dir, _env ->
      send(test, {:mix, args})

      case args do
        ["deps.get"] ->
          {out, status} = fetch
          if status == 0, do: File.write!(Path.join(dir, ".fetched"), "")
          {out, status}

        ["deps.loadpaths" | _] ->
          if File.exists?(Path.join(dir, ".fetched")), do: {"", 0}, else: {@mismatch, 1}
      end
    end
  end

  defp mix_calls do
    receive do
      {:mix, args} -> [args | mix_calls()]
    after
      0 -> []
    end
  end

  defp land(ctx, fetch) do
    {:ok, _} = Land.enqueue(ctx.lane, "lane/a", change: "a")

    Gatehouse.Config.with_scoped(:ready_cmd, mix_stub(fetch), fn ->
      Land.run(ctx.main,
        steps: fn _step, _entry, _lane -> :ok end,
        prune: fn _root, _opts -> %{freed: 0} end
      )
    end)
  end

  @tag scenario: "coding-loop/FR-832/S1"
  test "coding-loop/FR-832/S1 a merge that raises a dependency fetches it", ctx do
    change!(ctx.lane, "mix.lock", ~s|%{"ash": {:hex, :ash, "3.38.0"}}\n|)

    assert {:ok, [%{"outcome" => "landed"}]} = land(ctx, {"", 0})

    assert mix_calls() == [
             ["deps.loadpaths", "--no-compile"],
             ["deps.get"],
             ["deps.loadpaths", "--no-compile"]
           ]
  end

  @tag scenario: "coding-loop/FR-832/S2"
  test "coding-loop/FR-832/S2 a merge that leaves the lock alone runs no check", ctx do
    change!(ctx.lane, "lib/a.ex", "a\n")

    assert {:ok, [%{"outcome" => "landed"}]} = land(ctx, {"", 0})
    assert mix_calls() == []
  end

  @tag scenario: "coding-loop/FR-832/S3"
  test "coding-loop/FR-832/S3 a failed fetch is refused with its cause", ctx do
    change!(ctx.lane, "mix.lock", ~s|%{"ash": {:hex, :ash, "3.38.0"}}\n|)
    base = git(ctx.main, ["rev-parse", "main"])

    assert {:waiting, [%{"outcome" => "waiting", "step" => step, "finding" => finding}]} =
             land(ctx, {"Failed to fetch ash\n", 1})

    assert step == "merge"
    assert finding =~ "dependencies do not match mix.lock after one mix deps.get"
    assert finding =~ "Failed to fetch ash"
    assert [%{"branch" => "lane/a"}] = Land.queue(ctx.main)
    assert git(ctx.main, ["rev-parse", "main"]) == base
  end

  test "a rebase onto a base that moved mix.lock fetches it", ctx do
    change!(ctx.lane, "lib/a.ex", "a\n")
    change!(ctx.main, "mix.lock", ~s|%{"ash": {:hex, :ash, "3.38.0"}}\n|)

    assert {:ok, [%{"outcome" => "landed"}]} = land(ctx, {"", 0})
    assert ["deps.loadpaths", "--no-compile"] in mix_calls()
  end
end
