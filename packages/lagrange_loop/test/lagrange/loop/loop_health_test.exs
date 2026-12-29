defmodule Lagrange.Loop.LoopHealthTest do
  # protects: coding-loop/FR-271 to FR-273 a waiting change names its root cause, a
  # failed loop's change stays waiting, a failed unit is released, retried, then parked,
  # a loop idle with work says so once, and coding-loop/FR-274 a red base opens an item.
  use Lagrange.Loop.Case, async: false

  import ExUnit.CaptureIO

  alias Lagrange.Loop.{Claims, Config, Inbox, Worktree}
  alias Lagrange.Loop.Store.{Event, Loop, LoopMove}

  defp loop!(root, changes, outcome) do
    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: changes, base: "main", kind: "code", owner: System.pid()},
        action: :start
      )

    ended =
      Ash.create!(
        Event,
        %{loop_id: loop.id, repo_root: root, change: hd(changes), kind: "loop_ended", data: %{}},
        action: :record
      )

    {Ash.update!(loop, %{outcome: outcome}, action: :finish), ended}
  end

  defp waits(root),
    do: for(i <- Inbox.items(root), i.kind == "wait", into: %{}, do: {i.change, i.reason})

  @tag scenario: "coding-loop/FR-271/S1"
  test "a dependency finished but not archived holds no start", %{dir: dir} do
    root =
      repo!(dir, %{
        "a" => planned("status: approved\n", %{tasks: "## 1. Work\n\n- [x] 1.1 Done\n"}),
        "b" => planned("status: approved\ndepends_on: [a]\n")
      })

    loop!(root, ["a"], :converged)

    decision = tick(root)

    # `a` starts again to be archived: its only code loop ran at no commit of this
    # base (`coding-loop/FR-269/S4`); `b` starts beside it on the met dependency.
    assert decision.start == [["a"], ["b"]]
    refute List.keymember?(decision.waiting, "a", 0)
    refute List.keymember?(decision.waiting, "b", 0)
    refute Map.has_key?(waits(root), "b")
  end

  @tag scenario: "coding-loop/FR-271/S4"
  test "a cited requirement that has not landed is named with its open task", %{dir: dir} do
    root =
      repo!(dir, %{
        "a" =>
          planned("status: approved\n", %{
            spec:
              "## ADDED Requirements\n\n### Requirement: `fixture-x/FR-101` - a rule\n\nThe system SHALL hold.\n",
            tasks:
              "## 1. Work\n\n- [x] 1.1 Prepare\n\n## 2. Rule\n\n- [ ] 2.1 Build `fixture-x/FR-101`\n"
          }),
        "b" =>
          planned("status: approved\ndepends_on: [a]\n", %{
            tasks: tasks(["1.1 Use `fixture-x/FR-101`"])
          })
      })

    tick(root)

    assert waits(root)["b"] ==
             "waiting on a, of which b cites `fixture-x/FR-101`, open in task 2.1"
  end

  @tag scenario: "coding-loop/FR-271/S2"
  test "a chain names the first cause", %{dir: dir} do
    root =
      repo!(dir, %{
        "a" => planned("status: draft\n"),
        "b" => planned("status: approved\ndepends_on: [a]\n"),
        "c" => planned("status: approved\ndepends_on: [b]\n")
      })

    tick(root)

    assert waits(root)["b"] == "waiting on a, a draft"
    assert waits(root)["c"] == "waiting on b, which waits on a, a draft"
  end

  @tag scenario: "coding-loop/FR-2234/S1"
  test "a line spells each dependency's own wait once", %{dir: dir} do
    levels = 8

    lattice =
      for n <- 1..levels, side <- ["x", "y"], into: %{"a" => planned("status: draft\n")} do
        deps = if n == 1, do: "a", else: "x#{n - 1}, y#{n - 1}"
        {"#{side}#{n}", planned("status: approved\ndepends_on: [#{deps}]\n")}
      end

    root = repo!(dir, Map.put(lattice, "z", planned("status: approved\ndepends_on: [x8, y8]\n")))

    tick(root)
    line = waits(root)["z"]

    for n <- 1..levels, side <- ["x", "y"] do
      assert line |> String.split("#{side}#{n}, which waits on") |> length() == 2,
             "#{side}#{n} is spelled once in #{line}"
    end

    assert line =~ "a, a draft"
    assert byte_size(line) < 2_000
  end

  @tag scenario: "coding-loop/FR-271/S2"
  test "changes that share a reason make one summary line with their count" do
    reason = "waiting behind resher, first in the host's order"
    waiting = for id <- ~w(a b c d e), do: {id, reason}

    summary =
      Lagrange.Loop.Watch.summary(%{
        commit: "0123456789abcdef",
        start: [],
        plan: [],
        waiting: [{"f", "waiting on a, a draft"} | waiting]
      })

    assert [_head, shared, own] = String.split(summary, "\n")

    assert shared ==
             "  5 changes (a, b, c, ...): waiting behind resher, first in the host's order"

    assert own == "  f: waiting on a, a draft"
  end

  @tag scenario: "coding-loop/FR-271/S2"
  test "a waiting change keeps its item when its reason changes", %{dir: dir} do
    root = Path.join(dir, "repo")

    old =
      Inbox.open(root, %{
        kind: "wait",
        addressee: "orchestrator",
        change: "b",
        reason: "x",
        key: "wait:b:1"
      })

    Inbox.waits(root, [{"b", "waiting on a, a draft"}])
    [item] = Inbox.rows(root)
    Inbox.waits(root, [{"b", "waiting on a, whose loop ended stalled"}])

    assert [%{id: id, reason: "waiting on a, whose loop ended stalled"}] = Inbox.rows(root)

    assert id == item.id
    refute id == old.id
  end

  @tag scenario: "coding-loop/FR-271/S3"
  test "a failed loop's change stays in the waiting list", %{dir: dir} do
    root = repo!(dir, %{"d" => planned()})
    {loop, ended} = loop!(root, ["d"], :failed)
    at = ended.inserted_at |> DateTime.truncate(:second) |> DateTime.to_iso8601()

    decision = tick(root)

    assert decision.start == []
    refute_received {:started, _, _, _}

    # coding-loop/FR-665: the line also names when the failed change retries.
    reason = "its loop #{String.slice(loop.id, 0, 8)} ended failed at #{at}; failed (merits); "

    assert [{"d", line}] = decision.waiting
    assert String.starts_with?(line, reason)
    assert line =~ "retries when main moves on"
    assert waits(root) == %{"d" => line}
  end

  @tag scenario: "coding-loop/FR-271/S3"
  test "a dependency whose loop failed names that loop", %{dir: dir} do
    root =
      repo!(dir, %{"d" => planned(), "e" => planned("status: approved\ndepends_on: [d]\n")})

    {loop, _} = loop!(root, ["d"], :stalled)

    tick(root)

    assert waits(root)["e"] ==
             "waiting on d, whose loop #{String.slice(loop.id, 0, 8)} ended stalled"
  end

  # A `systemctl` that reads a unit's state from `units/UNIT` (default
  # `failed`), its result as `exit-code`, and exits 1 for every call while
  # `down` exists; a `journalctl` whose last line is a crash, exiting 1
  # while `nojournal` exists.
  defp units!(dir) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(Path.join(bin, "units"))

    script!(bin, "systemctl", """
    [ -f #{bin}/down ] && { echo "Failed to connect to bus" >&2; exit 1; }
    for u; do :; done
    case "$*" in
      *ActiveState*) cat #{bin}/units/$u 2>/dev/null || echo failed ;;
      *Result*) printf 'Result=exit-code\\nExecMainStatus=1\\n' ;;
    esac
    """)

    script!(bin, "journalctl", """
    [ -f #{bin}/nojournal ] && { echo "No journal files were found." >&2; exit 1; }
    printf 'starting\\n** (RuntimeError) boom\\n'
    """)

    bin
  end

  defp script!(bin, name, body) do
    path = Path.join(bin, name)
    File.write!(path, "#!/bin/sh\n" <> body)
    File.chmod!(path, 0o755)
  end

  defp on_wait(dir),
    do: "[on_wait: \"cat >> #{dir}/on_wait.log; echo >> #{dir}/on_wait.log\""

  defp notified(dir) do
    case File.read(Path.join(dir, "on_wait.log")) do
      {:ok, text} -> text |> String.split("\n", trim: true) |> Enum.map(&JSON.decode!/1)
      _ -> []
    end
  end

  defp unit_loop!(root, change) do
    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: [change], base: "main", kind: "code", owner: System.pid()},
        action: :start
      )

    Ash.update!(loop, %{owner: "lagrange-loop-" <> String.slice(loop.id, 0, 8)}, action: :place)
  end

  # A unit loop the watch's orphan pass already finished `failed`: a change has one
  # live loop (`coding-loop/FR-293`), so an earlier failure ended before the next start.
  defp orphaned_unit_loop!(root, change) do
    loop = unit_loop!(root, change)

    Ash.create!(
      Event,
      %{
        loop_id: loop.id,
        repo_root: root,
        kind: "orphaned",
        data: %{"owner" => loop.owner, "unit" => loop.owner, "result" => "exit-code"}
      },
      action: :record
    )

    LoopMove.finish(loop, :failed)
  end

  defp shared!(dir, root) do
    remote = Path.join(dir, "shared.git")
    git!(dir, ["init", "-b", "main", "-q", "--bare", remote])
    git!(root, ["remote", "add", "server", remote])
    git!(root, ["push", "-q", "server", "main"])
  end

  defp unit_tick(root, bin, opts \\ []),
    do: tick(root, Keyword.put(opts, :path, bin <> ":" <> System.get_env("PATH", "")))

  @tag scenario: "coding-loop/FR-272/S4"
  test "an unreadable unit is not alive", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()}, config: "[health: [unit_retries: 0]]")
    shared!(dir, root)
    bin = units!(dir)
    loop = unit_loop!(root, "c")
    File.write!(Path.join(bin, "units/" <> loop.owner), "active\n")
    :ok = Claims.claim(root, "c", Claims.loop(root))
    assert Map.has_key?(Claims.read(root), "c")
    File.write!(Path.join(bin, "down"), "")

    unit_tick(root, bin)

    assert Ash.get!(Loop, loop.id).outcome == :failed
    assert [%{data: data}] = events(loop, "orphaned")
    assert data["result"] =~ ~r/^unavailable: .*Failed to connect to bus/
    refute Map.has_key?(Claims.read(root), "c")
    refute_received {:started, _, _, _}
  end

  @tag scenario: "coding-loop/FR-273/S1"
  test "a first unit failure is recorded, released and retried", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    bin = units!(dir)
    loop = unit_loop!(root, "c")
    branch = Worktree.branch("c", String.slice(loop.id, 0, 8))
    git!(root, ["branch", branch, "main"])

    decision = unit_tick(root, bin)

    assert Ash.get!(Loop, loop.id).outcome == :failed
    assert [%{data: data}] = events(loop, "orphaned")
    assert data["unit"] == loop.owner
    assert data["result"] == "exit-code"
    assert data["status"] == "1"
    assert String.ends_with?(String.trim(data["tail"]), "** (RuntimeError) boom")
    assert decision.start == [["c"]]
    assert_received {:started, "code", ["c"], opts}
    assert opts[:from] == %{"c" => branch}
  end

  @tag scenario: "coding-loop/FR-273/S2"
  test "a second unit failure parks the change with the orchestrator", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()}, config: on_wait(dir) <> "]")
    bin = units!(dir)
    orphaned_unit_loop!(root, "c")
    newest = unit_loop!(root, "c")

    assert unit_tick(root, bin).start == []
    assert unit_tick(root, bin).start == []
    refute_received {:started, _, _, _}

    assert [item] = Enum.filter(Inbox.items(root), &(&1.kind == "orphaned"))
    assert item.addressee == "orchestrator"
    assert item.change == "c"
    assert item.reason =~ newest.owner
    assert item.reason =~ "** (RuntimeError) boom"
    assert item.reason =~ "mix lagrange.loop run c --from #{String.slice(newest.id, 0, 8)}"
    assert [%{"change" => "c"}] = Enum.filter(notified(dir), &(&1["kind"] == "orphaned"))
  end

  @tag scenario: "coding-loop/FR-273/S3"
  test "an unreadable journal still releases the loop", %{dir: dir} do
    root = repo!(dir, %{"c" => planned()})
    bin = units!(dir)
    File.write!(Path.join(bin, "nojournal"), "")
    loop = unit_loop!(root, "c")

    assert unit_tick(root, bin).start == [["c"]]
    assert [%{data: data}] = events(loop, "orphaned")
    assert data["tail"] =~ ~r/^unavailable: .*No journal files were found/
    assert data["result"] == "exit-code"
  end

  @stalled %{
    "a" => planned("status: draft\n"),
    "b" => planned("status: approved\ndepends_on: [a]\n")
  }

  defp later(minutes), do: DateTime.add(DateTime.utc_now(), minutes * 60, :second)

  defp stalls(root), do: Enum.filter(Inbox.items(root), &(&1.kind == "stall"))

  defp stall_tick(root, minutes, opts \\ []) do
    err =
      capture_io(:stderr, fn ->
        send(self(), {:tick, tick(root, [now: later(minutes)] ++ opts)})
      end)

    assert_received {:tick, decision}
    {decision, err |> String.split("\n") |> Enum.filter(&String.starts_with?(&1, "warning:"))}
  end

  defp stall_notices(dir), do: Enum.filter(notified(dir), &(&1["kind"] == "stall"))

  @tag scenario: "coding-loop/FR-272/S1"
  test "no stall item before the threshold, one after", %{dir: dir} do
    root = repo!(dir, @stalled, config: on_wait(dir) <> ", health: [stall_minutes: 30]]")
    loop!(root, ["x"], :converged)

    Ash.create!(
      Event,
      %{repo_root: root, change: "x", kind: "watch_started", data: %{}},
      action: :record
    )

    assert {_, []} = stall_tick(root, 29)
    assert stalls(root) == []

    assert {_, [warning]} = stall_tick(root, 31)
    assert warning =~ "1 changes wait"
    assert [item] = stalls(root)
    assert item.addressee == "orchestrator"
    assert item.reason =~ "b: waiting on a, a draft"
    assert [_] = stall_notices(dir)
  end

  @tag scenario: "coding-loop/FR-272/S2"
  test "later stalled ticks repeat nothing", %{dir: dir} do
    root = repo!(dir, @stalled, config: on_wait(dir) <> "]")

    assert {_, [_]} = stall_tick(root, 31)
    for m <- [32, 33, 34], do: assert({_, []} = stall_tick(root, m))

    assert [_] = stalls(root)
    assert [_] = stall_notices(dir)
  end

  @tag scenario: "coding-loop/FR-272/S3"
  test "the stall item closes when work moves", %{dir: dir} do
    root = repo!(dir, @stalled)
    stall_tick(root, 31)
    assert [_] = stalls(root)

    git!(root, ["rm", "-r", "-q", "openspec/changes/a"])
    archive!(root, "a")

    assert {%{start: [["b"]]}, []} = stall_tick(root, 32)
    assert stalls(root) == []
  end

  @tag scenario: "coding-loop/FR-272/S5"
  test "a long gate in a live unit is not a stall", %{dir: dir} do
    root =
      repo!(dir, Map.put(@stalled, "c", planned()), config: "[health: [output_minutes: nil]]")

    bin = units!(dir)
    loop = unit_loop!(root, "c")
    File.write!(Path.join(bin, "units/" <> loop.owner), "active\n")

    assert {_, []} = stall_tick(root, 120, path: bin <> ":" <> System.get_env("PATH", ""))
    assert Ash.get!(Loop, loop.id).outcome == nil
    assert stalls(root) == []
  end

  test "stall_minutes: nil opens no stall item", %{dir: dir} do
    root = repo!(dir, @stalled, config: "[health: [stall_minutes: nil]]")

    assert {_, []} = stall_tick(root, 600)
    assert stalls(root) == []
  end

  defp mirror!(dir, root) do
    mirror = Path.join(dir, "mirror.git")
    git!(dir, ["init", "-b", "main", "-q", "--bare", mirror])
    git!(root, ["remote", "add", "origin", mirror])
    git!(root, ["push", "-q", "origin", "main"])
    mirror
  end

  defp red!(mirror),
    do: File.write!(Path.join(mirror, "lagrange-green-failed"), "abc123\t/srv/x.log\n")

  defp reds(root), do: Enum.filter(Inbox.items(root), &(&1.kind == "red_base"))

  defp base_events(root) do
    Event
    |> Ash.Query.for_read(:in_repo, %{repo_root: root})
    |> Ash.read!()
    |> Enum.filter(&(&1.kind in ["base_red", "base_green"]))
  end

  @tag scenario: "coding-loop/FR-274/S1"
  test "red under the threshold opens nothing", %{dir: dir} do
    root = repo!(dir, %{}, config: "[health: [red_minutes: 120]]")
    red!(mirror!(dir, root))

    tick(root)
    tick(root, now: later(60))

    assert [%{kind: "base_red", data: %{"sha" => "abc123", "why" => "/srv/x.log"}}] =
             base_events(root)

    assert reds(root) == []
  end

  @tag scenario: "coding-loop/FR-274/S2"
  test "red past the threshold opens one item", %{dir: dir} do
    root = repo!(dir, %{}, config: on_wait(dir) <> "]")
    red!(mirror!(dir, root))

    tick(root)
    [red] = base_events(root)
    tick(root, now: later(121))
    tick(root, now: later(122))

    assert [item] = reds(root)
    assert item.addressee == "orchestrator"
    assert item.reason =~ "abc123"
    assert item.reason =~ "/srv/x.log"
    assert item.reason =~ red.inserted_at |> DateTime.truncate(:second) |> DateTime.to_iso8601()
    assert [_] = Enum.filter(notified(dir), &(&1["kind"] == "red_base"))
  end

  @tag scenario: "coding-loop/FR-274/S2"
  test "the red base item counts how far green is behind", %{dir: dir} do
    root = repo!(dir, %{})
    mirror = mirror!(dir, root)
    git!(root, ["push", "-q", "origin", "main:green"])
    git!(root, ["fetch", "-q", "origin", "green:refs/remotes/origin/green"])
    for n <- 1..2, do: git!(root, ["commit", "-q", "--allow-empty", "-m", "c#{n}"])
    red!(mirror)

    tick(root)
    tick(root, now: later(121))

    assert [item] = reds(root)
    assert item.reason =~ "green is 2 commits behind the base"
  end

  @tag scenario: "coding-loop/FR-274/S3"
  test "green closes the red base item", %{dir: dir} do
    root = repo!(dir, %{})
    mirror = mirror!(dir, root)
    red!(mirror)
    tick(root)
    tick(root, now: later(121))
    assert [_] = reds(root)

    File.rm!(Path.join(mirror, "lagrange-green-failed"))
    tick(root, now: later(122))

    assert [%{kind: "base_red"}, %{kind: "base_green"}] = base_events(root)
    assert reds(root) == []
  end

  test "a stall item names the red base", %{dir: dir} do
    root = repo!(dir, @stalled)
    red!(mirror!(dir, root))

    stall_tick(root, 31)

    assert [item] = stalls(root)
    assert item.reason =~ "the base is red at abc123"
  end

  test "health: holds the thresholds, each minutes key may be nil" do
    assert Enum.sort(Config.validate([])[:health]) ==
             [
               converge_hours: 24,
               failed_retries: 2,
               failed_retry_hours: 6,
               harness_pressure: 30,
               host_repo: nil,
               idle_use: 0.5,
               machine_backoff_minutes: 15,
               machine_retries: 2,
               output_minutes: 120,
               parked_minutes: 30,
               red_minutes: 120,
               slot_wait_minutes: 30,
               stall_cooldown_minutes: 30,
               stall_minutes: 30,
               stall_retries: 2,
               steward_silent_minutes: nil,
               tail_lines: 40,
               unit_retries: 1
             ]

    assert Config.validate(health: [stall_minutes: nil])[:health][:stall_minutes] == nil

    assert_raise ArgumentError, ~r/stall_minutes/, fn ->
      Config.validate(health: [stall_minutes: -1])
    end

    assert_raise ArgumentError, ~r/unit_retries/, fn ->
      Config.validate(health: [unit_retries: nil])
    end
  end
end
