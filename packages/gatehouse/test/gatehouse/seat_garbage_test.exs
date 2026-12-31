# protects: the seat's daily prune removes aborted-fetch garbage older than its bound, keeps a live fetch's files, runs git gc --auto and reports the bytes; a bad bound removes nothing; a seat clone gets the sweep and no lane prune (testing/FR-2074)
defmodule Gatehouse.SeatGarbageTest do
  use ExUnit.Case, async: true

  alias Gatehouse.{Config, GitFixture}
  alias Mix.Tasks.Gatehouse.Seat.Prune, as: SeatPrune

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    {:ok, runs} = Agent.start_link(fn -> [] end)
    home = Path.join(dir, "home")

    runner = fn path, _env ->
      Agent.update(runs, &[path | &1])
      {"", 0}
    end

    Config.put_scoped(:seat, home: home, runner: runner)
    Config.put_scoped(:env, %{"GATEHOUSE_SEAT_GARBAGE_HOURS" => nil})
    {:ok, dir: dir, runs: runs}
  end

  defp repo!(dir, name) do
    repo = Path.join(dir, name)
    File.mkdir_p!(repo)
    GitFixture.repo!(repo, %{"a.txt" => "a\n"})
    repo
  end

  defp register!(paths) do
    registry = Gatehouse.Seat.Prune.registry()
    File.mkdir_p!(Path.dirname(registry))
    File.write!(registry, Enum.join(paths, "\n") <> "\n")
  end

  defp garbage!(repo, rel, bytes, hours_old) do
    path = Path.join([repo, ".git", "objects", rel])
    File.write!(path, String.duplicate("g", bytes))
    File.touch!(path, System.os_time(:second) - hours_old * 3600)
    path
  end

  defp packs(repo), do: Path.wildcard(Path.join(repo, ".git/objects/pack/pack-*.pack"))

  defp output(acc \\ []) do
    receive do
      {:mix_shell, :info, [text]} -> output([text | acc])
    after
      0 -> acc |> Enum.reverse() |> Enum.join("\n")
    end
  end

  defp seeded!(dir) do
    repo = repo!(dir, "seat")
    GitFixture.git!(repo, ["repack", "-q"])
    GitFixture.put!(repo, "b.txt", "b\n")
    GitFixture.commit!(repo, "b")
    GitFixture.git!(repo, ["repack", "-q"])
    GitFixture.git!(repo, ["config", "gc.autoPackLimit", "1"])
    old_pack = garbage!(repo, "pack/tmp_pack_old", 3000, 7)
    old_obj = garbage!(repo, "tmp_obj_old", 500, 7)
    young = garbage!(repo, "pack/tmp_pack_live", 200, 1)
    {repo, old_pack, old_obj, young}
  end

  @tag scenario: "testing/FR-2074/S1"
  test "old garbage goes, young garbage stays, gc --auto packs, and the bytes are named", ctx do
    {repo, old_pack, old_obj, young} = seeded!(ctx.dir)
    assert length(packs(repo)) == 2
    register!([repo])

    assert SeatPrune.run([]) == :ok

    refute File.exists?(old_pack)
    refute File.exists?(old_obj)
    assert File.exists?(young)
    assert length(packs(repo)) == 1
    assert output() =~ "garbage: removed 2 files, 3500 bytes in #{repo}"
  end

  @tag scenario: "testing/FR-2074/S2"
  test "a bound that does not parse removes nothing", ctx do
    {repo, old_pack, old_obj, young} = seeded!(ctx.dir)
    register!([repo])
    Config.put_scoped(:env, %{"GATEHOUSE_SEAT_GARBAGE_HOURS" => "soon"})

    assert SeatPrune.run([]) == :ok

    assert Enum.all?([old_pack, old_obj, young], &File.exists?/1)
    assert length(packs(repo)) == 2
    assert output() =~ "GATEHOUSE_SEAT_GARBAGE_HOURS=soon"
  end

  @tag scenario: "testing/FR-2074/S3"
  test "a clone with no linked worktree gets the sweep and no lane prune", ctx do
    clone = repo!(ctx.dir, "clone")
    old = garbage!(clone, "pack/tmp_pack_old", 100, 7)
    checkout = repo!(ctx.dir, "checkout")
    GitFixture.git!(checkout, ["worktree", "add", "-q", "-b", "lane/x", Path.join(ctx.dir, "x")])
    register!([clone, checkout])

    assert SeatPrune.run([]) == :ok

    refute File.exists?(old)
    assert Agent.get(ctx.runs, & &1) == [checkout]
    assert output() =~ "garbage: removed 1 files, 100 bytes in #{clone}"
  end
end
