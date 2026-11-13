defmodule Lagrange.Loop.SoftLimitTest do
  # protects: an overflowing task gets the stable-point message, keeps its
  # diff under its run's ref, commits a stable part, and ends in continue
  # or split by its rest's estimate; status counts the outcomes per kind.
  use Lagrange.Loop.Case, async: false

  alias Lagrange.Loop.{Runner, Status}

  @budget "[session_tokens: 220_000, soft_share: 0.8]"

  defp partial(rest, stable \\ []),
    do: %{
      "partial" => true,
      "done" => "half the lot",
      "not_done" => "the other half",
      "learned" => "lots are keyed by sku",
      "fragile" => "nothing",
      "next" => "write the rest",
      "stable_files" => stable,
      "rest_tokens" => rest
    }

  defp root!(dir, line \\ "1.1 Build the lot"),
    do: repo!(dir, %{"c" => %{tasks: tasks([line, "1.2 Then"])}}, config: @budget)

  defp overflow(loop), do: hd(events(loop, "overflow")).data

  @tag scenario: "coding-loop/FR-053/S1"
  test "past the soft share the coder gets the stable-point message and ends partial",
       %{dir: dir} do
    root = root!(dir)

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{
          write: %{"lib/a.ex" => "wip"},
          calls: [100_000, 180_000, 181_000],
          soft_note: partial(300_000)
        },
        %{write: %{"lib/b.ex" => "b"}}
      ])

    [first | _] = ScriptedAgent.requests(script)
    assert first.soft
    assert first.settings =~ "LAGRANGE_LOOP_SOFT"
    assert overflow(loop)["kind"] == "soft"
    [run | _] = runs(loop)
    assert git!(root, ["show", "#{run.ref}:lib/a.ex"]) == "wip"
  end

  @tag scenario: "coding-loop/FR-053/S2"
  test "a rest that fits continues in a new session on the kept diff", %{dir: dir} do
    root = root!(dir)
    test = self()

    {{:ok, :converged, loop}, script} =
      run_loop(root, ["c"], [
        %{
          write: %{"lib/a.ex" => "wip"},
          calls: [100_000, 180_000, 181_000],
          soft_note: partial(30_000)
        },
        %{
          run: fn req -> send(test, {:kept, File.read(Path.join(req.cwd, "lib/a.ex"))}) end,
          write: %{"lib/a.ex" => "done"}
        },
        %{write: %{"lib/b.ex" => "b"}}
      ])

    [first, cont | _] = ScriptedAgent.requests(script)
    assert overflow(loop)["outcome"] == "continue"
    assert cont.resume == nil
    refute cont.session == first.session
    assert cont.prompt =~ "## Handoff"
    assert cont.prompt =~ "the other half"
    assert_received {:kept, {:ok, "wip"}}
    assert events(loop, "repair") == []
  end

  @tag scenario: "coding-loop/FR-053/S3"
  test "a stable part passing alone is committed as a ticked subtask", %{dir: dir} do
    root = root!(dir)

    {{:ok, :waiting, loop}, _} =
      run_loop(root, ["c"], [
        %{
          write: %{"lib/stock/lot.ex" => "lot", "lib/stock/rest.ex" => "rest"},
          calls: [100_000, 180_000, 181_000],
          soft_note: partial(300_000, ["lib/stock/lot.ex"])
        },
        %{write: %{"lib/b.ex" => "b"}}
      ])

    branch = "loop/c/#{String.slice(loop.id, 0, 8)}"
    assert hd(subjects(root, branch)) == "c: task 1.1.1, a stable part of 1.1"
    assert git!(root, ["show", "#{branch}~1:lib/stock/lot.ex"]) == "lot"

    assert git!(root, ["show", "#{branch}~1:openspec/changes/c/tasks.md"]) =~
             "  - [x] 1.1.1 Stable part: `lib/stock/lot.ex`"

    [run | _] = runs(loop)
    assert git!(root, ["show", "#{run.ref}:lib/stock/rest.ex"]) == "rest"
  end

  @tag scenario: "coding-loop/FR-053/S4"
  test "a rest too large for a new session splits and parks with overflow", %{dir: dir} do
    root = root!(dir)

    {{:ok, :waiting, loop}, _} =
      run_loop(root, ["c"], [
        %{
          write: %{"lib/a.ex" => "wip"},
          calls: [100_000, 180_000, 181_000],
          soft_note: partial(250_000)
        },
        %{write: %{"lib/b.ex" => "b"}}
      ])

    o = overflow(loop)
    assert o["outcome"] == "split"
    assert o["reason"] =~ "250000"
    [run, next] = runs(loop)
    assert run.state == :waiting
    assert run.ask =~ ~r/^overflow/
    assert git!(root, ["show", "#{run.ref}:lib/a.ex"]) == "wip"
    assert next.state == :converged
  end

  @tag scenario: "coding-loop/FR-053/S5"
  test "a coder that ignores the message is stopped at the budget and its work kept",
       %{dir: dir} do
    root = root!(dir)

    # The note-less halt continues once (`coding-loop/FR-377`), so the loop may converge;
    # the kept work is read from the overflow's ref, not from a parked run.
    {{:ok, _outcome, loop}, script} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "wip"}, calls: [100_000, 180_000, 230_000, 240_000]},
        %{write: %{"lib/b.ex" => "b"}}
      ])

    [first | _] = ScriptedAgent.requests(script)
    assert first.halted
    o = overflow(loop)
    assert o["kind"] == "hard"
    assert o["outcome"] in ["continue", "split", "choose"]
    assert git!(root, ["show", "#{o["ref"]}:lib/a.ex"]) == "wip"
  end

  @tag scenario: "coding-loop/FR-053/S5"
  test "a rewrite with a reason reverts the stable parts and starts over, the ref kept",
       %{dir: dir} do
    root = root!(dir)
    test = self()
    red = %{"lib/r1.ex" => "RED", "lib/r2.ex" => "RED", "lib/r3.ex" => "RED"}

    {{:ok, :waiting, loop}, script} =
      run_loop(root, ["c"], [
        %{
          write: Map.put(red, "lib/stock/lot.ex", "lot"),
          calls: [100_000, 180_000, 181_000],
          soft_note: partial(30_000, ["lib/stock/lot.ex"])
        },
        %{write: %{"lib/b.ex" => "b"}},
        %{
          run: fn req ->
            send(
              test,
              {:tree, File.exists?(Path.join(req.cwd, "lib/stock/lot.ex")),
               File.exists?(Path.join(req.cwd, "lib/r1.ex"))}
            )
          end,
          write: %{"lib/a.ex" => "a"}
        }
      ])

    assert overflow(loop)["outcome"] == "choose"
    [run, _] = runs(loop)

    opts = [
      agent: ScriptedAgent,
      agent_opts: [script: script],
      check: fn d, _, _, _ -> check(d) end
    ]

    id = String.slice(run.id, 0, 8)

    assert {:error, "a rewrite needs a stated reason" <> _} =
             Runner.answer(root, id, "rewrite", opts)

    {:ok, :converged} = Runner.answer(root, id, "rewrite: the lot approach is wrong", opts)

    [first, _, again] = ScriptedAgent.requests(script)
    assert again.resume == nil
    refute again.session == first.session
    assert again.prompt =~ "the lot approach is wrong"
    assert again.prompt =~ "the other half"
    assert_received {:tree, false, false}

    branch = "loop/c/#{String.slice(loop.id, 0, 8)}"

    assert Enum.take(subjects(root, branch), -2) ==
             ["c: revert the stable parts of task 1.1 for a rewrite", "Build the lot"]

    assert git!(root, ["show", "#{run.ref}:lib/r1.ex"]) == "RED"
    assert [%{data: %{"outcome" => "rewrite", "reverted" => [_]}}] = events(loop, "outcome")

    assert Status.format([], [], Status.metrics(events(loop))) =~ "1 rewrite"
  end

  @tag scenario: "coding-loop/FR-234/S1"
  test "a blocked note parks the task with its blocker and adds no stable part", %{dir: dir} do
    root = root!(dir)
    note = Map.merge(partial(nil, ["lib/a.ex"]), %{"blocked" => "change x has not landed"})

    {{:ok, :waiting, loop}, _} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "wip"}, calls: [100_000, 180_000, 181_000], soft_note: note},
        %{write: %{"lib/b.ex" => "b"}}
      ])

    o = overflow(loop)
    assert o["outcome"] == "blocked"
    assert o["stable"] == nil
    [run, next] = runs(loop)
    assert run.state == :waiting
    assert run.ask == "blocked: task 1.1: change x has not landed"
    assert next.state == :converged
    branch = "loop/c/#{String.slice(loop.id, 0, 8)}"
    refute Enum.any?(subjects(root, branch), &(&1 =~ "stable part"))
  end

  @tag scenario: "coding-loop/FR-234/S2"
  test "stable files that are only the change's tasks.md add no subtask", %{dir: dir} do
    root = root!(dir)
    progress = "openspec/changes/c/tasks.md"

    {{:ok, :waiting, loop}, _} =
      run_loop(root, ["c"], [
        %{
          write: %{"lib/a.ex" => "wip"},
          calls: [100_000, 180_000, 181_000],
          soft_note: partial(300_000, [progress])
        },
        %{write: %{"lib/b.ex" => "b"}}
      ])

    assert overflow(loop)["stable"] == nil
    branch = "loop/c/#{String.slice(loop.id, 0, 8)}"
    refute Enum.any?(subjects(root, branch), &(&1 =~ "stable part"))
    refute git!(root, ["show", "#{branch}:#{progress}"]) =~ "Stable part"
  end

  @tag scenario: "coding-loop/FR-234/S3"
  test "a stable-part subtask lands under its own task after earlier tasks grew tasks.md",
       %{dir: dir} do
    root =
      repo!(dir, %{"c" => %{tasks: tasks(["1.1 First", "1.2 Second", "1.3 Third"])}},
        config: @budget
      )

    progress = "openspec/changes/c/tasks.md"

    grown =
      "## 1. Work\n\n- [ ] 1.1 First\n  note one\n  note two\n  note three\n" <>
        "- [ ] 1.2 Second\n- [ ] 1.3 Third\n"

    {{:ok, :waiting, loop}, _} =
      run_loop(root, ["c"], [
        %{write: %{"lib/a.ex" => "a", progress => grown}},
        %{
          write: %{"lib/stock/lot.ex" => "lot", "lib/stock/rest.ex" => "rest"},
          calls: [100_000, 180_000, 181_000],
          soft_note: partial(300_000, ["lib/stock/lot.ex"])
        },
        %{write: %{"lib/c.ex" => "c"}}
      ])

    branch = "loop/c/#{String.slice(loop.id, 0, 8)}"
    lines = root |> git!(["show", "#{branch}:#{progress}"]) |> String.split("\n")
    at = Enum.find_index(lines, &(&1 =~ "1.2 Second"))
    assert Enum.at(lines, at + 1) =~ "  - [x] 1.2.1 Stable part: `lib/stock/lot.ex`"
    assert length(events(loop, "overflow")) == 1
  end

  @tag scenario: "coding-loop/FR-053/S6"
  test "status lists the overflowed tasks and counts the outcomes per kind" do
    ev = fn kind, task, data ->
      %{kind: kind, change: "c", loop_id: "l", data: Map.put(data, "task", task)}
    end

    o = fn task, outcome ->
      ev.("overflow", task, %{
        "kind" => "soft",
        "estimate" => 40_000,
        "size" => 150_000,
        "outcome" => outcome,
        "apps" => ["stock"],
        "kept_tokens" => 150_000
      })
    end

    events = [
      o.("1.1", "continue"),
      ev.("closed", "1.1", %{"tokens" => 1000, "session" => "s"}),
      o.("1.2", "continue"),
      ev.("closed", "1.2", %{"tokens" => 2000, "session" => "s"}),
      o.("1.3", "split"),
      ev.("verdict", "1.3", %{"verdict" => "waiting"})
    ]

    text = Status.format([], [], Status.metrics(events))
    assert text =~ "1.1: soft, estimate 40000, actual 150000, continue"
    assert text =~ "1.3: soft, estimate 40000, actual 150000, split"

    assert text =~
             "stock: 2 continue, 1 split, 0 rewrite; kept 450000 tokens, spent 3000 until closed"
  end
end
