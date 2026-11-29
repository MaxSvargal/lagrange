defmodule Gatehouse.OpenSpec.LandLeadTimeTest do
  # protects: coding-loop/FR-683 - each landing carries its lead time and status prints it
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.Land
  alias Gatehouse.OpenSpec.Land.Store

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    main = Path.join(dir, "repo")
    put(main, "README.md", "fixture\n")
    git_init(main)
    commit(main, "init")
    {:ok, main: main, dir: dir}
  end

  defp head(path) do
    {out, 0} = System.cmd("git", ~w(rev-parse HEAD), cd: path)
    String.trim(out)
  end

  defp at(time), do: "2026-11-21T#{time}:00Z"

  @tag scenario: "coding-loop/FR-683/S1"
  test "the lead time runs from the first queue entry, not the newest head", ctx do
    x = Path.join([ctx.dir, "wt", "x"])
    git(ctx.main, ["worktree", "add", "-q", "-b", "lane/x", x, "main"])
    put(x, "x.txt", "x\n")
    commit(x, "Add x")
    first = head(x)
    put(x, "x.txt", "x two\n")
    commit(x, "Change x")

    store = Store.dir(ctx.main)
    entry = %{"branch" => "lane/x", "change" => "x", "lane" => x}
    Store.put(store, Map.merge(entry, %{"head" => first, "queued" => at("10:00")}))
    Store.put(store, Map.merge(entry, %{"head" => head(x), "queued" => at("10:20")}))

    {:ok, landed_at, 0} = DateTime.from_iso8601(at("10:50"))
    Gatehouse.Config.put_scoped(:land_now, fn -> landed_at end)

    assert {:ok, [landed]} = Land.run(ctx.main, steps: fn _step, _entry, _lane -> :ok end)
    assert landed["outcome"] == "landed"
    assert landed["queued"] == at("10:00")
    assert landed["lead_s"] == 3000
    assert [%{"lead_s" => 3000}] = Land.status(ctx.main).outcomes
  end

  @tag scenario: "coding-loop/FR-683/S2"
  test "status prints the median and p90 lead over the landed outcomes", ctx do
    store = Store.dir(ctx.main)
    assert {0, text} = Land.command(ctx.main, ["status"], [])
    assert text =~ "lead: none yet"

    for {kind, lead} <- [{"landed", 600}, {"failed", nil}, {"landed", 3600}, {"landed", 1200}] do
      outcome = %{"branch" => "lane/#{lead}", "outcome" => kind, "time" => at("11:00")}
      Store.log(store, if(lead, do: Map.put(outcome, "lead_s", lead), else: outcome))
    end

    Store.log(store, %{"branch" => "lane/old", "outcome" => "landed", "time" => at("09:00")})

    assert {0, text} = Land.command(ctx.main, ["status"], [])
    assert text =~ "lead: median 20 min, p90 60 min over 3 landings"
  end
end
