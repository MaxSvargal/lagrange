defmodule Lagrange.Loop.WasteAlertTest do
  # protects: coding-loop/FR-1668 the health pass finds one `waste:sessions` for
  # all sessions of the last day past a bound (rounds, peak context, polls,
  # repeated reads, bytes of one class) and one `waste:drafts` for the drafts
  # written this week; a session inside its bounds, or older than a day, gives none.
  use Lagrange.Loop.Case, async: true

  import Lagrange.Loop.WasteFixtures

  alias Lagrange.Loop.{HealthPass, Inbox}
  alias Lagrange.Loop.Store.Event
  alias Lagrange.Loop.Waste

  @now ~U[2026-11-29 04:00:00Z]

  setup %{dir: dir} do
    {:ok, root: repo!(dir, %{}), log: Path.join(dir, "decisions.tsv")}
  end

  defp keys(ctx, opts \\ []) do
    [log: ctx.log, units: nil, now: @now]
    |> Keyword.merge(opts)
    |> HealthPass.findings()
    |> Enum.map(& &1.key)
    |> Enum.filter(&String.starts_with?(&1, "waste"))
    |> Enum.sort()
  end

  @tag scenario: "coding-loop/FR-1668/S1"
  test "the sessions past a bound are one finding with counts and the costliest three", ctx do
    at = DateTime.add(@now, -3600)
    row!(ctx.root, "rounds000-1", at, %{"rounds" => 101, "weighted" => 900})
    row!(ctx.root, "peak0000-2", at, %{"peak" => 200_001, "polls" => 21, "weighted" => 800})
    row!(ctx.root, "polls000-3", at, %{"polls" => 21, "weighted" => 1})
    row!(ctx.root, "reads000-4", at, %{"repeated_reads" => 6, "weighted" => 2})

    row!(ctx.root, "bytes000-5", at, %{
      "weighted" => 700,
      "classes" => %{
        "mix format" => %{"calls" => 3, "bytes" => 100_001},
        "cat" => %{"calls" => 3, "bytes" => 100_002}
      }
    })

    assert keys(ctx) == ["waste:sessions"]
    [finding] = Waste.findings(now: @now)

    assert finding.cause =~
             "5 sessions of the last day passed a bound (polls of its own files 2, " <>
               "output of one class 1, peak context 1, repeated reads 1, rounds 1)"

    assert finding.cause =~
             "costliest: session rounds00 of some-change task 1.1 passed rounds 101 over 100; session peak0000"

    assert finding.cause =~ "mix format output 100001 bytes over 100000"
    refute finding.cause =~ "polls000"
    refute finding.cause =~ "reads000"
    assert finding.evidence == "mix lagrange.loop metrics --waste"
  end

  @tag scenario: "coding-loop/FR-1668/S1"
  test "the finding is one alert item, revised by the next pass and resolved when all age out",
       ctx do
    row!(ctx.root, "loud0000-1", DateTime.add(@now, -3600), %{"rounds" => 150})

    opts = [log: ctx.log, units: nil, config: []]

    assert %{opened: [key]} = HealthPass.run(ctx.root, [now: @now] ++ opts)
    assert key =~ "waste:sessions"
    row!(ctx.root, "more0000-2", DateTime.add(@now, -1800), %{"rounds" => 151})
    assert %{opened: []} = HealthPass.run(ctx.root, [now: DateTime.add(@now, 60)] ++ opts)
    assert [item] = Enum.filter(Inbox.items(ctx.root), &(&1.kind == "alert"))
    assert item.reason =~ "2 sessions of the last day"
    assert item.reason =~ "rounds 150 over 100"

    assert %{resolved: [^key]} =
             HealthPass.run(ctx.root, [now: DateTime.add(@now, 2 * 86_400)] ++ opts)

    assert Enum.filter(Inbox.items(ctx.root), &(&1.kind == "alert")) == []
  end

  @tag scenario: "coding-loop/FR-1668/S2"
  test "a session on a bound, a quiet one and one older than a day give none", ctx do
    at = DateTime.add(@now, -3600)

    row!(ctx.root, "onbound0-1", at, %{
      "rounds" => 100,
      "peak" => 200_000,
      "polls" => 20,
      "repeated_reads" => 5,
      "classes" => %{"cat" => %{"calls" => 1, "bytes" => 100_000}}
    })

    row!(ctx.root, "quiet000-2", at)
    row!(ctx.root, "old00000-3", DateTime.add(@now, -2 * 86_400), %{"rounds" => 500})

    assert keys(ctx) == []
  end

  @tag scenario: "coding-loop/FR-1668/S2"
  test "a limit passed in `limits` overrides the bound", ctx do
    row!(ctx.root, "custom00-1", DateTime.add(@now, -60), %{"rounds" => 60})

    assert keys(ctx) == []
    assert keys(ctx, limits: [waste_rounds: 50]) == ["waste:sessions"]
  end

  @tag scenario: "coding-loop/FR-1668/S3"
  test "the drafts the pass wrote this week are one `waste:drafts`, each class once", ctx do
    for {class, week} <- [{"cat", "2026-W48"}, {"cat", "2026-W49"}, {"du", "2026-W49"}] do
      Ash.create!(
        Event,
        %{
          repo_root: "product",
          change: "cut-agent-waste-in-#{class}",
          kind: "waste_draft",
          data: %{
            "class" => class,
            "this" => 900,
            "previous" => 300,
            "week" => week,
            "path" => "/state/cut-agent-waste-in-#{class}"
          }
        },
        action: :record
      )
    end

    assert [finding] = Waste.findings(now: @now)
    assert finding.key == "waste:drafts"
    assert [_, _] = String.split(finding.cause, "`cat` from 300 to 900")
    assert finding.cause =~ "`du` from 300 to 900"
    assert finding.evidence =~ "/state/cut-agent-waste-in-cat"
    assert finding.evidence =~ "/state/cut-agent-waste-in-du"
    assert keys(ctx) == ["waste:drafts"]
  end
end
