# protects: coding-loop/FR-10010 the watch's wait items and crash alerts are
# kept with one read and batched writes per tick; plain ExUnit because the
# check counts store queries, which no example table of a resource action reads
defmodule Lagrange.Loop.InboxSyncTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Crashes, Inbox}
  alias Lagrange.Loop.Store.Loop

  defp waits(n, reason \\ "waits"), do: for(i <- 1..n, do: {"c#{i}", "#{reason} #{i}"})

  defp open_waits(root),
    do: for(i <- Inbox.rows(root), i.kind == "wait", into: %{}, do: {i.change, i.reason})

  defp queries(fun), do: length(LagrangeTestKit.Queries.capture_queries(fun))

  @tag scenario: "coding-loop/FR-10010/S1"
  test "an unchanged tick reads the wait items once, however many wait", %{dir: dir} do
    root = Path.join(dir, "repo")

    for n <- [10, 1000] do
      Inbox.waits(root, waits(n))
      assert map_size(open_waits(root)) == n
      assert queries(fn -> Inbox.waits(root, waits(n)) end) == 1
    end
  end

  @tag scenario: "coding-loop/FR-10010/S2"
  test "a tick opens the new waits, revises a changed reason and closes the rest", %{dir: dir} do
    cost = fn root, n ->
      Inbox.waits(root, waits(n))
      wanted = [{"c1", "waits 1"}, {"c2", "now behind c1"} | for(i <- 1..n, do: {"n#{i}", "new"})]

      {queries(fn -> Inbox.waits(root, wanted) end), open_waits(root) == Map.new(wanted)}
    end

    assert {few, true} = cost.(Path.join(dir, "few"), 3)
    assert {^few, true} = cost.(Path.join(dir, "many"), 300)
  end

  @tag scenario: "coding-loop/FR-10010/S2"
  test "the crash alerts of many changes cost the same reads as of one", %{dir: dir} do
    root = Path.join(dir, "repo")

    exhausted = fn prefix, n ->
      for i <- 1..n, into: %{} do
        loop =
          Ash.create!(
            Loop,
            %{repo_root: root, changes: ["#{prefix}#{i}"], base: "main", kind: "code"},
            action: :start
          )

        {"#{prefix}#{i}", {3, loop}}
      end
    end

    one = exhausted.("one", 1)
    many = exhausted.("many", 200)
    approved = MapSet.new(Map.keys(one) ++ Map.keys(many))

    Crashes.alert(root, [], one, approved)
    single = queries(fn -> Crashes.alert(root, [], one, approved) end)
    Crashes.alert(root, [], many, approved)

    assert queries(fn -> Crashes.alert(root, [], many, approved) end) == single
    assert length(Enum.filter(Inbox.rows(root), &(&1.kind == "crashed"))) == 200
  end
end
