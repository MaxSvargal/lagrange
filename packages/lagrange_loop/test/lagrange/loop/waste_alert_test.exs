defmodule Lagrange.Loop.WasteAlertTest do
  # protects: coding-loop/FR-1668 the health pass finds `waste:SESSION` for a
  # session of the last day past a bound (rounds, peak context, polls, repeated
  # reads, bytes of one class) and `waste-draft:NAME` for a draft written this
  # week; a session inside its bounds, or older than a day, gives none.
  use Lagrange.Loop.Case, async: false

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
  test "each bound finds its session, naming the figure and the bound", ctx do
    at = DateTime.add(@now, -3600)
    row!(ctx.root, "rounds000-1", at, %{"rounds" => 101})
    row!(ctx.root, "peak0000-2", at, %{"peak" => 200_001})
    row!(ctx.root, "polls000-3", at, %{"polls" => 21})
    row!(ctx.root, "reads000-4", at, %{"repeated_reads" => 6})

    row!(ctx.root, "bytes000-5", at, %{
      "classes" => %{"mix format" => %{"calls" => 3, "bytes" => 100_001}}
    })

    assert keys(ctx) ==
             ~w(waste:bytes000 waste:peak0000 waste:polls000 waste:reads000 waste:rounds00)

    finding =
      HealthPass.findings(log: ctx.log, units: nil, now: @now)
      |> Enum.find(&(&1.key == "waste:rounds00"))

    assert finding.cause =~ "rounds 101 over 100"
    assert finding.cause =~ "some-change"
    assert finding.cause =~ "task 1.1"
    assert finding.evidence == "mix lagrange.loop metrics --waste"

    mix_format =
      HealthPass.findings(log: ctx.log, units: nil, now: @now)
      |> Enum.find(&(&1.key == "waste:bytes000"))

    assert mix_format.cause =~ "mix format output 100001 bytes over 100000"
  end

  @tag scenario: "coding-loop/FR-1668/S1"
  test "a finding is one alert item, kept once and resolved when the session ages out", ctx do
    row!(ctx.root, "loud0000-1", DateTime.add(@now, -3600), %{"rounds" => 150})

    opts = [log: ctx.log, units: nil, config: []]

    assert %{opened: [key]} = HealthPass.run(ctx.root, [now: @now] ++ opts)
    assert key =~ "waste:loud0000"
    assert %{opened: []} = HealthPass.run(ctx.root, [now: DateTime.add(@now, 60)] ++ opts)
    assert [item] = Enum.filter(Inbox.items(ctx.root), &(&1.kind == "alert"))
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
    assert keys(ctx, limits: [waste_rounds: 50]) == ["waste:custom00"]
  end

  @tag scenario: "coding-loop/FR-1668/S3"
  test "a draft the pass wrote this week is `waste-draft:NAME`, once", ctx do
    for week <- ["2026-W48", "2026-W49"] do
      Ash.create!(
        Event,
        %{
          repo_root: "product",
          change: "cut-agent-waste-in-cat",
          kind: "waste_draft",
          data: %{
            "class" => "cat",
            "this" => 900,
            "previous" => 300,
            "week" => week,
            "path" => "/state/cut-agent-waste-in-cat"
          }
        },
        action: :record
      )
    end

    assert [finding] =
             Waste.findings(now: @now) |> Enum.filter(&(&1.key =~ "waste-draft"))

    assert finding.key == "waste-draft:cut-agent-waste-in-cat"
    assert finding.cause =~ "`cat` grew from 300 to 900 bytes"
    assert finding.evidence == "/state/cut-agent-waste-in-cat"
    assert keys(ctx) == ["waste-draft:cut-agent-waste-in-cat"]
  end
end
