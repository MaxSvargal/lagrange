# protects: coding-loop/FR-1574 - a landing clone registers every configured merge driver after its fetch, and a missing one refuses the merge.
# Plain ExUnit: the drivers live in a real clone's git config and run inside real merges.
defmodule Gatehouse.MergeDriversCloneTest do
  use ExUnit.Case, async: true

  alias Gatehouse.{Config, GitFixture, HotfixLand, MergeDrivers}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @script Path.expand("../../priv/tasks_merge.exs", __DIR__)
  @changes for n <- 1..12, do: "openspec/changes/c#{n}/rehearsal.txt"

  setup %{tmp_dir: dir} do
    seed = Path.join(dir, "seed")
    File.mkdir_p!(seed)
    attributes = "openspec/changes/*/rehearsal.txt merge=record record-tree=lib\n"
    records = Map.new(@changes, &{&1, "cli: 0\ntree: none\n"})

    GitFixture.repo!(
      seed,
      Map.merge(records, %{".gitattributes" => attributes, "lib/a" => "a\n"})
    )

    for lane <- ~w(one two) do
      GitFixture.git!(seed, ["checkout", "-q", "-b", "lane/" <> lane, "main"])
      for path <- @changes, do: GitFixture.put!(seed, path, "cli: #{lane}\ntree: #{lane}\n")
      GitFixture.commit!(seed, lane)
    end

    GitFixture.git!(seed, ["checkout", "-q", "main"])
    remote = Path.join(dir, "remote.git")
    GitFixture.git!(dir, ["clone", "-q", "--bare", seed, remote])
    clone = Path.join(dir, "clone")
    GitFixture.git!(dir, ["clone", "-q", remote, clone])

    # The clone as train69 found it: three drivers named by hand, `record` missing.
    known =
      for {"merge." <> name, _} = row <- MergeDrivers.config(@script),
          name =~ ~r/tasks|regen/,
          do: row

    MergeDrivers.set(clone, [{"user.name", "t"}, {"user.email", "t@t"} | known])
    {:ok, clone: clone, remote: remote}
  end

  @tag scenario: "coding-loop/FR-1574/S1"
  test "the fetch of a landing registers every row of the config", %{clone: clone} do
    assert MergeDrivers.check(clone, @script) == {:error, ["record", "po", "bookkeeping"]}
    assert {:ok, _lines} = land(clone, ~w(--dry-run lane/one))
    assert MergeDrivers.check(clone, @script) == :ok

    for {key, value} <- MergeDrivers.config(@script),
        do: assert(GitFixture.git!(clone, ["config", key]) == value <> "\n")
  end

  @tag scenario: "coding-loop/FR-1574/S2"
  test "a missing or different driver refuses the merge, naming it and the clone", ctx do
    MergeDrivers.set(ctx.clone, [{"merge.po.driver", "true"}])
    before = GitFixture.git!(ctx.remote, ["rev-parse", "main"])
    # Git takes no write while another process holds the config's lock file.
    File.write!(Path.join(ctx.clone, ".git/config.lock"), "")

    assert {{:error, 7}, lines} = land(ctx.clone, ~w(lane/one lane/two))

    assert List.last(lines) =~
             "no merge before #{ctx.clone} runs the merge driver record, po, bookkeeping;"

    refute Enum.any?(lines, &(&1 =~ ~r/MERGED|CONFLICT/))
    assert GitFixture.git!(ctx.remote, ["rev-parse", "main"]) == before

    events = File.read!(Gatehouse.Events.path(ctx.clone))
    assert events =~ ~s("merge_driver_missing")
    assert events =~ ~s("driver":"record")
    assert events =~ ~s("clone":"clone")
  end

  @tag scenario: "coding-loop/FR-1574/S3"
  test "twelve records two lanes rewrote merge without a conflict", ctx do
    assert {:ok, lines} = land(ctx.clone, ~w(lane/one lane/two))

    assert "MERGED lane/two" in lines

    for path <- @changes,
        do: refute(GitFixture.git!(ctx.remote, ["show", "main:" <> path]) =~ "<<<")
  end

  defp land(clone, argv) do
    {:ok, opts} = HotfixLand.parse(argv)
    result = Config.with_scoped(:mix, "true", fn -> HotfixLand.run(clone, opts) end)
    {result, Gatehouse.LockFixture.lines() |> Enum.flat_map(&String.split(&1, "\n"))}
  end
end
