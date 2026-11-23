defmodule Lagrange.Loop.RunwayTest do
  # protects: coding-loop/FR-755 the watch warns the orchestrator while the
  # startable work still lasts.
  use Lagrange.Loop.Case, async: true

  require Ash.Query

  alias Lagrange.Loop.{Config, Runway}
  alias Lagrange.Loop.Store.{Event, Item}

  @config Config.validate([])

  defp row(id, tasks, extra \\ %{}) do
    Map.merge(
      %{
        id: id,
        status: "approved",
        open: [],
        dangling: [],
        person: [],
        tasks: tasks,
        lane_kind: nil
      },
      extra
    )
  end

  defp items(root),
    do: Item |> Ash.Query.filter(repo_root == ^root and kind == "runway") |> Ash.read!()

  @tag scenario: "coding-loop/FR-755/S1"
  test "the item opens before the queue is empty", %{dir: dir} do
    root = Path.join(dir, "r")
    now = DateTime.utc_now()

    rows = [
      row("a", 7),
      row("b", 5),
      row("held", 9),
      row("blocked", 4, %{open: ["a"]}),
      row("asks", 3),
      row("d1", 2, %{status: "draft"})
    ]

    ctx = %{
      lanes: 2,
      now: now,
      held: %{"held" => :spend},
      person_items: %{"asks" => "which API?"}
    }

    runway = Runway.tick(root, rows, @config, ctx)

    assert %{hours: 3.0, tasks: 12, median: 30, lanes: 2, kinds: nil} = runway
    assert [%{addressee: "orchestrator", key: key, reason: reason}] = items(root)
    assert key == "runway:" <> root
    assert reason =~ "runway 3.0 hours of 4 (12 open tasks, median 30 minutes, 2 lanes)"
    assert reason =~ "drafts awaiting approval: d1 (2 tasks)"
    assert reason =~ "person items: asks (unblocks 3 tasks): which API?"

    assert [%{data: %{"hours" => 3.0}}] =
             Event |> Ash.Query.filter(repo_root == ^root and kind == "runway") |> Ash.read!()

    # The watch's tick computes it from the base.
    product = repo!(Path.join(dir, "w"), %{"c" => planned()})
    tick(product)
    assert [%{reason: "runway " <> _}] = items(product)
  end

  @tag scenario: "coding-loop/FR-755/S2"
  test "the item closes and does not repeat", %{dir: dir} do
    root = Path.join(dir, "r")
    t = DateTime.utc_now()
    low = [row("a", 2), row("d1", 10, %{status: "draft"})]
    ctx = %{lanes: 1, now: t}

    for n <- 0..2, do: Runway.tick(root, low, @config, %{ctx | now: DateTime.add(t, n * 60)})
    assert [%{closed_at: nil}] = items(root)

    approved = [row("a", 2), row("d1", 10)]
    Runway.tick(root, approved, @config, %{ctx | now: DateTime.add(t, 180)})
    assert [%{closed_at: nil}] = items(root)

    Runway.tick(root, approved, @config, %{ctx | now: DateTime.add(t, 180 + 300)})
    assert [%{closed_at: nil}] = items(root)

    Runway.tick(root, approved, @config, %{ctx | now: DateTime.add(t, 180 + 600)})
    assert [%{closed_at: closed}] = items(root)
    assert closed

    # Off.
    off = Config.validate(orchestrator: [runway_hours: nil])
    other = Path.join(dir, "off")
    Runway.tick(other, low, off, ctx)
    assert items(other) == []
  end

  @tag scenario: "coding-loop/FR-755/S3"
  test "a hidden empty kind shows", %{dir: dir} do
    root = Path.join(dir, "r")

    rows = [
      row("f", 12, %{lane_kind: "feature"}),
      row("h", 3, %{lane_kind: "hardening", open: ["x"]})
    ]

    runway =
      Runway.tick(root, rows, Config.validate(orchestrator: [runway_hours: 8]), %{
        lanes: 1,
        now: DateTime.utc_now()
      })

    assert runway.kinds == %{"feature" => 6.0, "hardening" => 0.0}
    assert [%{reason: reason}] = items(root)
    assert reason =~ "; feature 6.0 hours, hardening 0.0 hours;"
  end
end
