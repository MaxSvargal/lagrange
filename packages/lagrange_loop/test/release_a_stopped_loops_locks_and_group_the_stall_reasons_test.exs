defmodule Lagrange.Loop.StoppedLocksTest do
  # protects: coding-loop/FR-10008 (and FR-10467, a waiting run's change) a stopped loop's kept claim holds its change but no
  # lock, so changes on the same paths start; coding-loop/FR-10009 the stall warning
  # names the reasons the waiting changes wait, grouped, the 10 most frequent.
  use Lagrange.Loop.Case, async: false

  import ExUnit.CaptureIO

  alias Lagrange.Loop.{Claims, Health}
  alias Lagrange.Loop.Store.{Event, Lease, Loop, TaskRun}

  defp remote!(dir, root) do
    remote = Path.join(dir, "shared.git")
    git!(dir, ["init", "-b", "main", "-q", "--bare", remote])
    git!(root, ["remote", "add", "server", remote])
    git!(root, ["push", "-q", "server", "main"])
  end

  defp stopped!(root, change) do
    Loop
    |> Ash.create!(%{repo_root: root, changes: [change], base: "main", kind: "code"},
      action: :start
    )
    |> Ash.update!(%{outcome: :stopped}, action: :finish)
  end

  @tag scenario: "coding-loop/FR-10008/S1"
  test "a stopped loop's kept claim holds its change and no path lock", %{dir: dir} do
    root =
      repo!(dir, %{
        "c" => planned("status: approved\n", %{tasks: tasks(["1.1 Edit `lib/c.ex`"])}),
        "d" => planned("status: approved\n", %{tasks: tasks(["1.1 Edit `lib/d.ex`"])})
      })

    remote!(dir, root)
    stopped!(root, "c")
    assert Claims.claim(root, "c", Claims.loop(root), locks: ["path:lib"]) == :ok

    decision = tick(root)

    assert ["d"] in decision.start
    refute List.keymember?(decision.waiting, "d", 0)
    assert {"c", reason} = List.keyfind(decision.waiting, "c", 0)
    assert reason =~ "release --force c"
    assert %{locks: []} = Enum.find(Claims.live(root), &(&1.change == "c"))
  end

  @tag scenario: "coding-loop/FR-10467/S1"
  test "a change whose run waits on an ask gives back its claim and its path lock", %{dir: dir} do
    root =
      repo!(dir, %{
        "c" => planned("status: approved\n", %{tasks: tasks(["1.1 Edit `lib/c.ex`"])}),
        "d" => planned("status: approved\n", %{tasks: tasks(["1.1 Edit `lib/d.ex`"])})
      })

    remote!(dir, root)

    loop =
      Loop
      |> Ash.create!(%{repo_root: root, changes: ["c"], base: "main", kind: "code"},
        action: :start
      )
      |> Ash.update!(%{outcome: :waiting}, action: :finish)

    TaskRun
    |> Ash.create!(%{loop_id: loop.id, repo_root: root, change: "c", task: "1.1", branch: "c"},
      action: :start
    )
    |> Ash.update!(%{ask: "blocked: which currency does it post?"}, action: :park)

    assert Claims.claim(root, "c", Claims.loop(root), locks: ["path:lib"]) == :ok

    decision = tick(root)

    assert ["d"] in decision.start
    refute Enum.find(Claims.live(root), &(&1.change == "c"))
  end

  @tag scenario: "coding-loop/FR-10008/S2"
  test "a key an ended loop kept is given back on the next tick", %{dir: dir} do
    root =
      repo!(dir, %{
        "c" => planned("status: approved\n", %{tasks: tasks(["1.1 Edit `lib/c.ex`"])})
      })

    ended =
      Ash.create!(Loop, %{repo_root: root, changes: ["c"], base: "main"}, action: :refused)

    Ash.create!(
      Lease,
      %{repo_root: root, change: "c", loop_id: ended.id, holder: "gone/boot/1"},
      action: :take
    )

    tick(root)

    assert_received {:started, "code", ["c"], _opts}
    assert for(l <- Ash.read!(Lease), l.loop_id == ended.id, do: l) == []

    assert [%{change: "c", data: %{"loop" => loop}}] =
             for(e <- Ash.read!(Event), e.kind == "key_given_back", do: e)

    assert loop == ended.id
  end

  @tag scenario: "coding-loop/FR-10009/S1"
  test "the stall warning groups the waiting reasons, the 10 most frequent first", %{dir: dir} do
    root = repo!(dir, %{"a" => planned()})

    Ash.create!(Event, %{repo_root: root, kind: "watch_started", data: %{}}, action: :record)

    waiting =
      for(i <- 1..5, do: {"lock-#{i}", "waiting on the path lock of lib"}) ++
        [{"slot-1", "no free slot"}, {"slot-2", "no free slot"}, {"bare", nil}] ++
        for(i <- 1..10, do: {"own-#{i}", "reason #{i}"})

    tick = %{
      start: [],
      plan: [],
      live: [],
      waiting: waiting,
      now: DateTime.add(DateTime.utc_now(), 3600, :second)
    }

    err = capture_io(:stderr, fn -> Health.stall(root, tick, health: [stall_minutes: 30]) end)

    assert [head | lines] = String.split(err, "\n", trim: true)
    assert head =~ ~r/^warning: the loop is idle with work since .*: 18 changes wait$/

    assert Enum.take(lines, 2) == [
             "  5 waiting on the path lock of lib: lock-1, lock-2, lock-3 and 2 more",
             "  2 no free slot: slot-1, slot-2"
           ]

    assert length(lines) == 11
    assert "  1 no reason recorded: bare" in lines
    assert List.last(lines) == "  and 3 more reasons"
  end
end
