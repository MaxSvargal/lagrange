defmodule Lagrange.Loop.StewardWaitsOnChangeTest do
  # protects: coding-loop/FR-1879 the steward holds a run that waits on another
  # change and resumes it when that change lands; coding-loop/FR-1880 each hold,
  # resume, drop and stale hold leaves a digest row.
  use Lagrange.Loop.Case, async: true

  import Lagrange.Loop.Test.StewardCase

  alias Lagrange.Loop.Steward
  alias Lagrange.Loop.Steward.Digest

  @now ~U[2026-11-28 10:00:00Z]
  @widget "add-the-widget"
  @gadget "fix-the-gadget"

  setup %{dir: dir} do
    ctx = steward_setup(dir)
    write!(ctx.root, "openspec/changes/#{@widget}/tasks.md", "- [ ] 1.1 A\n")
    write!(ctx.root, "openspec/changes/#{@gadget}/tasks.md", "- [ ] 1.1 A\n")
    write!(ctx.root, "openspec/changes/own-change/tasks.md", "- [ ] 1.1 A\n")
    write!(ctx.root, "openspec/changes/archive/2026-11-01-old-change/tasks.md", "- [x] 1.1 A\n")
    git!(ctx.root, ["add", "-A"])
    git!(ctx.root, ["commit", "-q", "-m", "changes"])
    {:ok, ctx}
  end

  defp entry(limits \\ []),
    do: [
      id: "waits",
      action: :answer,
      repo: "product",
      trigger: [row: "ask", addressee: "orchestrator"],
      limits: [rule: "waits_on_change"] ++ limits
    ]

  defp ask!(ctx, id, text),
    do:
      row!(ctx, %{
        "row" => "ask",
        "id" => id,
        "run" => "run-" <> id,
        "addressee" => "orchestrator",
        "change" => "own-change",
        "task" => "1.1",
        "ask" => text
      })

  defp blocked(change), do: "blocked: depends on change #{change}, not yet on main"

  defp archive_on_main!(ctx, change) do
    git!(ctx.root, [
      "mv",
      "openspec/changes/#{change}",
      "openspec/changes/archive/2026-11-29-#{change}"
    ])

    git!(ctx.root, ["commit", "-q", "-m", "archive #{change}"])
  end

  defp received do
    receive do
      {:steward, {:answer, text}, id} -> [{id, text} | received()]
    after
      0 -> []
    end
  end

  defp at(n), do: [now: DateTime.add(@now, n * 300)]
  defp days(d, n \\ 0), do: [now: DateTime.add(@now, d * 86_400 + n * 300)]

  defp waits(ctx), do: Steward.state(ctx.state)["waits"]

  defp digest(ctx, now, kind),
    do: Enum.filter(Digest.entries(ctx.root, now), &(&1["kind"] == kind))

  @tag scenario: "coding-loop/FR-1879/S1"
  test "a wait on an open change is held and then resumed", ctx do
    policy!(ctx, [entry()])
    ask!(ctx, "ask:a", blocked(@widget))

    pass(ctx, at(0))
    assert received() == []

    pass(ctx, at(1))
    assert [{"ask:a", hold}] = received()
    assert hold =~ "hold: #{@widget} has not landed"
    assert hold =~ "(steward rule waits_on_change)"
    assert %{"run-ask:a" => %{"change" => @widget}} = waits(ctx)

    pass(ctx, at(2))
    assert received() == []

    archive_on_main!(ctx, @widget)
    pass(ctx, at(3))
    assert [{"ask:a", resume}] = received()
    assert resume =~ "#{@widget} landed: merge main and go on"
    assert waits(ctx) == %{}

    pass(ctx, at(4))
    assert received() == []
  end

  @tag scenario: "coding-loop/FR-1879/S2"
  test "an ask that cannot be held is skipped", ctx do
    policy!(ctx, [entry()])
    ask!(ctx, "ask:old", blocked("old-change"))
    ask!(ctx, "ask:none", blocked("no-such-change"))
    ask!(ctx, "ask:own", blocked("own-change"))

    pass(ctx, at(0))
    pass(ctx, at(1))

    assert received() == []
    assert Steward.state(ctx.state)["done"] == %{}
    assert waits(ctx) == %{}
  end

  @tag scenario: "coding-loop/FR-1879/S3"
  test "a hold that never ends escalates once", ctx do
    policy!(ctx, [entry(hold_days: 7)])
    ask!(ctx, "ask:s", blocked(@gadget))
    ask!(ctx, "ask:d", blocked(@gadget))

    pass(ctx, at(0))
    pass(ctx, at(1))
    assert length(received()) == 2

    row!(ctx, %{"row" => "closed", "id" => "closed:d", "run" => "run-ask:d"})
    pass(ctx, days(8))
    pass(ctx, days(8, 1))

    assert received() == []
    assert [stale] = digest(ctx, days(8)[:now], "stale_hold")
    assert stale["text"] =~ "run-ask:s"
    assert [_dropped] = digest(ctx, days(8)[:now], "dropped")
    assert %{"run-ask:s" => %{"stale" => true}} = waits(ctx)
    refute Map.has_key?(waits(ctx), "run-ask:d")
  end

  @tag scenario: "coding-loop/FR-1879/S4"
  test "a resume another decider answered first drops the hold", ctx do
    policy!(ctx, [entry()])
    ask!(ctx, "ask:a", blocked(@widget))

    pass(ctx, at(0))
    pass(ctx, at(1))
    assert [{"ask:a", _hold}] = received()

    archive_on_main!(ctx, @widget)
    decided = "already decided by ann at 2026-11-28 10:12:00Z: merge main"

    assert [{"resume:run-ask:a", skipped}] =
             pass(ctx, at(3) ++ [replies: [answer: {:error, decided}]])

    assert skipped == "skipped: " <> decided
    assert [{"ask:a", _resume}] = received()
    assert waits(ctx) == %{}
    assert [dropped] = digest(ctx, at(3)[:now], "dropped")
    assert dropped["text"] =~ "run-ask:a"
    assert dropped["text"] =~ "already decided by ann"

    pass(ctx, at(4) ++ [replies: [answer: {:error, decided}]])
    assert received() == []
    assert Steward.state(ctx.state)["tries"] == %{}
  end

  @tag scenario: "coding-loop/FR-1880/S1"
  test "the digest names every step", ctx do
    policy!(ctx, [entry(hold_days: 7)])
    ask!(ctx, "ask:a", blocked(@widget))
    ask!(ctx, "ask:s", blocked(@gadget))
    ask!(ctx, "ask:d", blocked(@gadget))

    pass(ctx, at(0))
    pass(ctx, at(1))
    holds = digest(ctx, @now, "hold")
    assert length(holds) == 3

    archive_on_main!(ctx, @widget)
    row!(ctx, %{"row" => "closed", "id" => "closed:d", "run" => "run-ask:d"})
    pass(ctx, days(8))
    later = days(8)[:now]

    steps =
      holds ++
        digest(ctx, later, "resume") ++
        digest(ctx, later, "dropped") ++
        digest(ctx, later, "stale_hold")

    assert Enum.map(steps, & &1["kind"]) |> Enum.frequencies() ==
             %{"hold" => 3, "resume" => 1, "dropped" => 1, "stale_hold" => 1}

    for {run, change} <- [{"a", @widget}, {"s", @gadget}, {"d", @gadget}],
        step <- Enum.filter(steps, &(&1["text"] =~ "run-ask:#{run} ")) do
      assert step["text"] =~ change
      assert step["text"] =~ "(ask ask:#{run})"
    end
  end
end
