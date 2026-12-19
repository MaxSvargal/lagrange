# guards: a stalled flow reaches the orchestrator without a person: the
# steward keeps one `alert` item per repository while a trigger holds over
# the last hour (finish parks of one reason, landing ratio, seat use, task
# commits), the orchestrator's inbox wait wakes on it, the brief's vitals
# list it first, and it closes once the trigger clears. Plain ExUnit: each
# trigger needs its own store rows and its own clearing step.
defmodule Lagrange.Loop.StewardStallTest do
  use Lagrange.Loop.Case, async: true

  require Ash.Query

  alias Lagrange.Loop.{HealthPass, Inbox, Orchestrator}
  alias Lagrange.Loop.Steward.{Repository, Stall}
  alias Lagrange.Loop.Store.{Event, Item, Loop}

  defp watch!(root, ready \\ 0),
    do: HealthPass.ticked(root, 60, DateTime.utc_now(), %{"ready" => ready})

  defp event!(root, kind, data, n \\ 1) do
    for _ <- 1..n//1,
        do: Ash.create!(Event, %{repo_root: root, kind: kind, data: data}, action: :record)
  end

  defp running!(root),
    do:
      Ash.create!(Loop, %{repo_root: root, changes: ["c"], base: "main", kind: "code"},
        action: :start
      )

  defp open(repo) do
    Item
    |> Ash.Query.filter(repo_root == ^repo and key == ^("stall:" <> repo) and is_nil(closed_at))
    |> Ash.read!()
  end

  defp now, do: DateTime.add(DateTime.utc_now(), 60)

  setup %{dir: dir} do
    root = Path.join(dir, "product")
    {:ok, root: root, repo: Repository.name(root)}
  end

  test "one finish-park reason three times opens one item naming it, its count and the resume",
       %{root: root, repo: repo} do
    watch!(root)
    event!(root, "finish_parked", %{"reason" => "review verdict unknown"}, 3)
    event!(root, "finish_parked", %{"reason" => "other"})

    assert [%{count: 3}] = Stall.check(repo, [], now())
    assert [%{count: 3}] = Stall.check(repo, [], now())
    assert [item] = open(repo)
    assert item.kind == "alert" and item.addressee == "orchestrator"
    assert item.reason =~ "3 finish parks in 1 h for one reason: review verdict unknown (3)"
    assert item.reason =~ "mix lagrange.loop resume --change CHANGE"

    assert Stall.check(repo, [], DateTime.add(now(), 3600)) == []
    assert open(repo) == []
  end

  test "two parks of one reason open nothing", %{root: root, repo: repo} do
    watch!(root)
    event!(root, "finish_parked", %{"reason" => "review verdict unknown"}, 2)
    assert Stall.check(repo, [], now()) == []
    assert open(repo) == []
  end

  test "a landing ratio under 0.8 with converged runs waiting opens the item; landing clears it",
       %{root: root, repo: repo} do
    watch!(root)
    event!(root, "closed", %{"commit" => "abc"}, 5)
    event!(root, "landed", %{})

    assert [%{count: 4, cause: cause}] = Stall.check(repo, [], now())
    assert cause =~ "landing: 1 landed of 5 converged in 1 h"
    assert [_] = open(repo)

    event!(root, "task_landed", %{}, 3)
    assert Stall.check(repo, [], now()) == []
    assert open(repo) == []
  end

  test "task commits under the floor while a loop runs open the item; the floor reads config",
       %{root: root, repo: repo} do
    watch!(root)
    event!(root, "closed", %{"commit" => "abc"})
    event!(root, "landed", %{})
    assert Stall.check(repo, [], now()) == []

    running!(root)
    assert [%{count: 1, cause: cause}] = Stall.check(repo, [], now())
    assert cause =~ "output: 1 task commits in 1 h, under the floor of 3"
    assert Stall.check(repo, [output_floor: 1], now()) == []
    assert open(repo) == []
  end

  test "a seat under a quarter of its target for the hour opens the item while work is startable",
       %{root: root, repo: repo} do
    watch!(root, 0)
    tick = %{"target" => 40, "running" => 2, "idle" => %{"hold" => 28, "no_work" => 10}}
    event!(root, "seat_tick", tick, 2)
    assert Stall.check(repo, [], now()) == []

    watch!(root, 5)
    assert [%{count: 38, cause: cause}] = Stall.check(repo, [], now())
    assert cause =~ "2 of 40, mostly hold, while 5 changes are startable"

    event!(root, "seat_tick", %{tick | "running" => 10})
    assert Stall.check(repo, [], now()) == []
    assert open(repo) == []
  end

  test "the orchestrator's wait wakes on the item and the brief's vitals list it first",
       %{dir: dir} do
    root = repo!(dir, %{})
    repo = Repository.name(root)
    watch!(root)
    assert [] = Inbox.wait_from(root, "orchestrator", 0, client: "stall")
    event!(root, "finish_parked", %{"reason" => "dangling slot link, gate exit 75"}, 4)

    Stall.check(repo, [], now())

    assert [%{key: key}] = Inbox.wait_from(root, "orchestrator", 1, client: "stall", poll_ms: 20)
    assert key == "stall:" <> repo

    lines = Orchestrator.brief(root).body |> String.split("\n")
    vitals = Enum.find_index(lines, &(&1 == "vitals:"))
    assert vitals < Enum.find_index(lines, &String.starts_with?(&1, "loops"))
    assert Enum.at(lines, vitals + 1) =~ "stalled flow: 4 finish parks in 1 h"
  end

  test "a steward pass keeps the item and a health pass leaves it open", %{dir: dir} do
    ctx = Lagrange.Loop.Test.StewardCase.steward_setup(dir)
    repo = Repository.name(ctx.root)
    watch!(ctx.root)
    event!(ctx.root, "finish_parked", %{"reason" => "verdict unknown"}, 3)

    Lagrange.Loop.Test.StewardCase.pass(ctx)
    assert [_] = open(repo)

    HealthPass.run(ctx.root, log: ctx.log, units: nil)
    assert [_] = open(repo)
  end
end
