# protects: coding-loop/FR-464 a dependency archived without its index row is satisfied
defmodule Lagrange.Loop.WatchArchiveRowTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Watch

  @index "openspec/changes/archive/INDEX.tsv"
  @header "date\tchange\tlevel\tcapabilities\tadded\tmodified\tremoved\trenamed\twhy\n"
  @archived "openspec/changes/archive/2026-11-14-a/proposal.md"

  defp ctx do
    %{
      paused: nil,
      limit: nil,
      live: [],
      plan_approval: :auto,
      line_tasks: 0,
      followups: MapSet.new(),
      followups_max: 10,
      ran: MapSet.new(),
      planning: MapSet.new()
    }
  end

  defp watch_tick(root),
    do: Watch.decide(Watch.read(root, Gatehouse.OpenSpec.settings(root)), ctx())

  defp b, do: %{"b" => planned("status: approved\ndepends_on: [a]\n")}

  defp named?(decision),
    do: Enum.any?(decision.waiting, fn {_id, reason} -> reason =~ "a, which names no change" end)

  @tag scenario: "coding-loop/FR-464/S1"
  test "coding-loop/FR-464/S1 a directory without a row satisfies the dependency", %{dir: dir} do
    root =
      repo!(dir, b(),
        files: %{@index => @header, @archived => "## Why\n\nA level.\n\n## What Changes\n"}
      )

    decision = watch_tick(root)

    assert ["b"] in decision.start
    refute named?(decision)
  end

  @tag scenario: "coding-loop/FR-464/S2"
  test "coding-loop/FR-464/S2 no directory and no row leaves the dependent waiting", %{
    dir: dir
  } do
    root = repo!(dir, b(), files: %{@index => @header})

    decision = watch_tick(root)

    refute ["b"] in decision.start
    assert named?(decision)
  end
end
