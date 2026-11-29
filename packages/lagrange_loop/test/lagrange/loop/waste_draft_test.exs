defmodule Lagrange.Loop.WasteDraftTest do
  # protects: coding-loop/FR-1669 a command class whose output bytes per session
  # grew by half and more between two weeks opens the draft
  # `cut-agent-waste-in-CLASS` with Evidence, a later week adds one Evidence line,
  # the same week writes nothing, and a class that did not grow (also when only
  # the number of sessions did) or has too few sessions writes nothing.
  use Lagrange.Loop.Case, async: false

  import Lagrange.Loop.WasteFixtures

  alias Lagrange.Loop.Store.Event
  alias Lagrange.Loop.Waste

  # A Sunday: ISO week 2026-W48.
  @now ~U[2026-11-29 03:00:00Z]

  setup %{dir: dir} do
    {:ok, root: repo!(dir, %{}), drafts: Path.join(dir, "drafts"), dir: dir}
  end

  defp week!(root, tag, days_ago, count, bytes, class \\ "cat") do
    for n <- 1..count do
      at = DateTime.add(@now, -days_ago * 86_400 - n * 600)

      row!(root, "#{tag}-#{String.pad_leading("#{n}", 3, "0")}", at, %{
        "classes" => %{class => %{"calls" => 3, "bytes" => bytes}}
      })
    end
  end

  defp drafts(), do: Ash.read!(Event) |> Enum.filter(&(&1.kind == "waste_draft"))

  @tag scenario: "coding-loop/FR-1669/S1"
  test "a class that grew opens a draft with Evidence", ctx do
    week!(ctx.root, "prev", 10, 6, 10_000)
    week!(ctx.root, "this", 2, 6, 40_000)

    assert [%{class: "cat", this: 40_000, previous: 10_000, sessions: sessions}] =
             Waste.grown(@now)

    assert length(sessions) == 3

    assert ["cut-agent-waste-in-cat"] = Waste.draft(ctx.root, ctx.drafts, Waste.grown(@now), @now)

    dir = Path.join(ctx.drafts, "cut-agent-waste-in-cat")
    assert File.read!(Path.join(dir, ".openspec.yaml")) =~ "status: draft"
    assert File.read!(Path.join(dir, "proposal.md")) =~ "40000 bytes of"
    design = File.read!(Path.join(dir, "design.md"))
    assert design =~ "## Evidence"

    assert design =~
             "2026-W48: `cat` printed 40000 bytes per coder session, 10000 the week before"

    assert File.read!(Path.join(dir, "tasks.md")) =~ "- [ ] 1.1"

    assert [event] = drafts()
    assert event.change == "cut-agent-waste-in-cat"
    assert event.data["week"] == "2026-W48"
    assert event.data["path"] == dir
  end

  @tag scenario: "coding-loop/FR-1669/S2"
  test "the same week writes nothing, a later week adds one Evidence line", ctx do
    week!(ctx.root, "prev", 10, 6, 10_000)
    week!(ctx.root, "this", 2, 6, 40_000)

    assert ["cut-agent-waste-in-cat"] =
             Waste.run(ctx.root, Path.join(ctx.dir, "no-homes"), now: @now, drafts: ctx.drafts).drafts

    assert [] =
             Waste.run(ctx.root, Path.join(ctx.dir, "no-homes"), now: @now, drafts: ctx.drafts).drafts

    assert length(drafts()) == 1

    later = DateTime.add(@now, 7 * 86_400)
    week!(ctx.root, "next", -5, 6, 90_000)

    assert ["cut-agent-waste-in-cat"] =
             Waste.draft(ctx.root, ctx.drafts, Waste.grown(later), later)

    design = File.read!(Path.join([ctx.drafts, "cut-agent-waste-in-cat", "design.md"]))
    assert length(Regex.scan(~r/^- 2026-W\d\d: /m, design)) == 2
    assert design =~ "2026-W49"
    assert length(drafts()) == 2
  end

  @tag scenario: "coding-loop/FR-1669/S3"
  test "more sessions of the same mean is no growth", ctx do
    week!(ctx.root, "prev", 10, 6, 40_000)
    week!(ctx.root, "this", 2, 12, 40_000)

    assert Waste.grown(@now) == []
    assert Waste.draft(ctx.root, ctx.drafts, Waste.grown(@now), @now) == []
    refute File.exists?(ctx.drafts)
  end

  @tag scenario: "coding-loop/FR-1669/S3"
  test "a growth of under half, a small total and too few sessions are not drafts", ctx do
    week!(ctx.root, "prev", 10, 6, 20_000)
    week!(ctx.root, "this", 2, 6, 29_000)
    assert Waste.grown(@now) == []

    week!(ctx.root, "small-prev", 10, 6, 1_000, "ls")
    week!(ctx.root, "small-this", 2, 6, 8_000, "ls")
    assert Waste.grown(@now) == []
  end

  @tag scenario: "coding-loop/FR-1669/S3"
  test "fewer than five sessions in a week is no basis", ctx do
    week!(ctx.root, "prev", 10, 4, 10_000)
    week!(ctx.root, "this", 2, 6, 90_000)
    assert Waste.grown(@now) == []

    week!(ctx.root, "prev2", 10, 2, 10_000)
    assert [%{class: "cat"}] = Waste.grown(@now)
  end

  @tag scenario: "coding-loop/FR-1669/S1"
  test "a class name becomes a plain draft name" do
    assert Waste.draft_name("git status") == "cut-agent-waste-in-git-status"
    assert Waste.draft_name("mix format") == "cut-agent-waste-in-mix-format"
    assert Waste.draft_name("Read") == "cut-agent-waste-in-read"
  end
end
