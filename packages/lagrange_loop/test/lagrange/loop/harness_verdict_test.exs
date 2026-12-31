# protects: coding-loop/FR-10177 a harness verdict at the finish gate is healed and retried, then
# requeued with one harness item, never parked; coding-loop/FR-10178 the watch starts a requeued
# change again after its backoff and requeues the finish parks of such verdicts;
# coding-loop/FR-10179 a seed is the loop group's to write; coding-loop/FR-10191 the heal repoints a
# build link into a gone deps cache first; a finish parked on a reviewer's unknown is requeued once;
# coding-loop/FR-10308 a finish parked on a landing push refused for a missing recorded pass is
# requeued once.
defmodule Lagrange.Loop.HarnessVerdictTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{HarnessVerdict, Inbox, Verdict, Warm}
  alias Lagrange.Loop.Store.{Event, Loop, LoopMove}

  @log "/var/log/gate/precommit.log"
  @one %{"c" => planned("status: approved\n", %{tasks: tasks(["1.1 Edit `lib/c1.ex`"])})}

  defp fixture(dir), do: repo!(dir, @one, files: %{"lib/c1.ex" => "ok\n"})

  # The finish gate fails `reds` times naming no step, as an exit 75 admission refusal does.
  defp gate(reds) do
    counter = :counters.new(1, [])

    fn wt, _gate, _base, opts ->
      c = check(wt)

      if opts[:prepush_by] == "loop-verdict" do
        :counters.add(counter, 1, 1)

        if :counters.get(counter, 1) <= reds,
          do: Map.merge(c, %{passed: false, failing: [], findings: [], exit: 75, log: @log}),
          else: c
      else
        c
      end
    end
  end

  defp heal do
    test = self()

    fn wt, root ->
      send(test, {:healed, wt, root})
      []
    end
  end

  defp open_items(root), do: Enum.filter(Inbox.items(root), &is_nil(&1.closed_at))

  @tag scenario: "coding-loop/FR-10177/S1"
  test "a finish gate the harness failed is healed and passes on its retry", %{dir: dir} do
    root = fixture(dir)

    {{:ok, :converged, loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}], check: gate(1), heal: heal())

    assert_received {:healed, _wt, ^root}
    assert [%{data: %{"log" => @log}}] = events(loop, "harness_heal")
    assert events(loop, "finish_parked") == []
    assert open_items(root) == []
  end

  @tag scenario: "coding-loop/FR-10177/S2"
  test "a finish gate that names no failing step and no finding requeues, never parks",
       %{dir: dir} do
    root = fixture(dir)

    {{:ok, :waiting, loop}, _} =
      run_loop(root, ["c"], [%{write: %{"lib/a.ex" => "a"}}],
        check: gate(:infinity),
        heal: heal()
      )

    assert events(loop, "finish_parked") == []
    assert [_] = events(loop, HarnessVerdict.requeued())
    assert [item] = open_items(root)
    assert item.key == "harness:finish:c"
    assert item.addressee == "orchestrator"
    assert item.reason =~ "harness:"
  end

  test "a red naming no step and no finding is the harness's, and so is a wall time" do
    assert Verdict.harness?(%{passed: false, failing: [], findings: []})
    assert Verdict.harness?(%{passed: false, exit: 75, failing: ["x"], findings: [%{}]})
    refute Verdict.harness?(%{passed: false, failing: ["lint"], findings: [%{}]})
    assert Verdict.harness?(%{passed: false, environment: :wall_time, findings: []})
    refute Verdict.harness?(%{passed: true, failing: [], findings: []})
  end

  @tag scenario: "coding-loop/FR-10191/S1"
  @tag subject: "coding-loop/FR-10191/S1/the-heal-before-a-warm"
  test "the heal points a link into a gone deps cache at the slot's deps/ before any warm", %{
    dir: dir
  } do
    wt = Path.join(dir, "slot")
    File.mkdir_p!(Path.join(wt, "deps/dep/include"))
    link = Path.join(wt, "_build/test/lib/dep/include")
    File.mkdir_p!(Path.dirname(link))
    File.ln_s!(Path.join(dir, "cache/deps-gone/deps/dep/include"), link)

    assert HarnessVerdict.heal(wt, Path.join(dir, "no-root")) == []
    assert File.read_link!(link) == Path.join(wt, "deps/dep/include")
  end

  defp parked_loop!(root) do
    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: ["c"], base: "main", kind: "code", owner: "gone"},
        action: :start
      )

    {:ok, loop} = LoopMove.park(loop)
    loop
  end

  @tag scenario: "coding-loop/FR-10178/S1"
  test "the watch requeues a finish parked on a harness verdict and starts it after its backoff",
       %{dir: dir} do
    root = repo!(dir, @one)
    loop = parked_loop!(root)
    reason = "the finish gate failed: ; log: #{@log}"

    Ash.create!(
      Event,
      %{
        loop_id: loop.id,
        repo_root: root,
        change: "c",
        kind: "finish_parked",
        data: %{"reason" => reason}
      },
      action: :record
    )

    Inbox.open(root, %{
      kind: "question",
      addressee: "orchestrator",
      change: "c",
      reason: reason,
      key: "finish:c:finish_gate"
    })

    decision = tick(root)
    assert decision.start == []
    assert [{"c", _wait}] = decision.waiting
    refute Enum.any?(open_items(root), &(&1.key == "finish:c:finish_gate"))
    assert [_] = events(loop, HarnessVerdict.requeued())

    later = DateTime.add(DateTime.utc_now(), 2, :hour)
    assert tick(root, now: later).start == [["c"]]
  end

  defp review_park!(root, loop) do
    reason = "the reviewer answered unknown twice, in two sessions"

    Ash.create!(
      Event,
      %{
        loop_id: loop.id,
        repo_root: root,
        change: "c",
        kind: "finish_parked",
        data: %{"reason" => reason}
      },
      action: :record
    )

    Inbox.open(root, %{
      kind: "question",
      addressee: "person",
      change: "c",
      reason: reason,
      key: "finish:c:review:unknown"
    })
  end

  test "a finish parked on a reviewer's unknown is requeued once and starts after its backoff",
       %{dir: dir} do
    root = repo!(dir, @one)
    loop = parked_loop!(root)
    review_park!(root, loop)

    assert tick(root).start == []
    refute Enum.any?(open_items(root), &(&1.key == "finish:c:review:unknown"))
    assert [%{data: %{"review" => "unknown"}}] = events(loop, HarnessVerdict.requeued())
    assert tick(root, now: DateTime.add(DateTime.utc_now(), 2, :hour)).start == [["c"]]

    review_park!(root, loop)
    HarnessVerdict.sweep(root)
    assert Enum.any?(open_items(root), &(&1.key == "finish:c:review:unknown"))
    assert [_] = events(loop, HarnessVerdict.requeued())
  end

  defp no_pass_park!(root, loop) do
    reason =
      "the landing failed: %{files: [], output: \"precommit has no recorded pass on 6d251ece; " <>
        "run `mix precommit` on a clean tree at it\"}"

    Ash.create!(
      Event,
      %{
        loop_id: loop.id,
        repo_root: root,
        change: "c",
        kind: "finish_parked",
        data: %{"reason" => reason}
      },
      action: :record
    )

    Inbox.open(root, %{
      kind: "question",
      addressee: "person",
      change: "c",
      reason: reason,
      key: "finish:c:land:5850e639"
    })
  end

  @tag scenario: "coding-loop/FR-10308/S4"
  test "a finish parked on a landing push refused for a missing pass is requeued once",
       %{dir: dir} do
    root = repo!(dir, @one)
    loop = parked_loop!(root)
    no_pass_park!(root, loop)

    assert tick(root).start == []
    refute Enum.any?(open_items(root), &(&1.key == "finish:c:land:5850e639"))
    assert [%{data: %{"landing" => "no_pass"}}] = events(loop, HarnessVerdict.requeued())
    assert tick(root, now: DateTime.add(DateTime.utc_now(), 2, :hour)).start == [["c"]]

    no_pass_park!(root, loop)
    HarnessVerdict.sweep(root)
    assert Enum.any?(open_items(root), &(&1.key == "finish:c:land:5850e639"))
    assert [_] = events(loop, HarnessVerdict.requeued())
  end

  test "a finish parked on another landing failure stays parked", %{dir: dir} do
    root = repo!(dir, @one)
    loop = parked_loop!(root)

    Inbox.open(root, %{
      kind: "question",
      addressee: "person",
      change: "c",
      reason: "the landing failed: %{files: [], output: \"! [rejected] main (fetch first)\"}",
      key: "finish:c:land:5850e639"
    })

    HarnessVerdict.sweep(root)
    assert Enum.any?(open_items(root), &(&1.key == "finish:c:land:5850e639"))
    assert events(loop, HarnessVerdict.requeued()) == []
  end

  @tag scenario: "coding-loop/FR-10178/S2"
  test "a finish parked on a named step stays parked", %{dir: dir} do
    root = repo!(dir, @one)
    loop = parked_loop!(root)

    Inbox.open(root, %{
      kind: "question",
      addressee: "orchestrator",
      change: "c",
      reason: "the finish gate failed: lint.comments; log: #{@log}",
      key: "finish:c:finish_gate"
    })

    tick(root)
    assert Enum.any?(open_items(root), &(&1.key == "finish:c:finish_gate"))
    assert events(loop, HarnessVerdict.requeued()) == []
  end

  @tag scenario: "coding-loop/FR-10179/S1"
  test "a seed's entries are the loop group's to read and write", %{dir: dir} do
    seed = Path.join(dir, "seed")
    file = Path.join(seed, "deps/phoenix/priv/core_components.ex.eex")
    File.mkdir_p!(Path.dirname(file))
    File.write!(file, "x")
    File.chmod!(file, 0o644)
    exe = Path.join(seed, "deps/phoenix/run")
    File.write!(exe, "x")
    File.chmod!(exe, 0o755)
    File.chmod!(Path.join(seed, "deps"), 0o755)

    Warm.share(seed)

    mode = &Bitwise.band(File.stat!(&1).mode, 0o7777)
    assert mode.(file) == 0o664
    assert mode.(exe) == 0o775
    assert mode.(Path.join(seed, "deps")) == 0o2775
  end
end
