# protects: coding-loop/FR-2045 a direction is an item closed with evidence or refused; an unanswered one is a health finding
defmodule Lagrange.Loop.DirectionTest do
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{HealthPass, Inbox}
  alias Lagrange.Loop.Store.Event

  require Ash.Query

  defp direction(root, args) do
    LagrangeTestKit.Shell.capture()
    Mix.Tasks.Lagrange.Loop.command(["direction" | args], root: root)
    assert_received {:mix_shell, :info, [line]}
    line
  end

  defp send!(root, decision, done) do
    direction(root, [
      "send",
      "--to",
      "orchestrator",
      "--decision",
      decision,
      "--reason",
      "prepush holds every landing",
      "--done",
      done,
      "--evidence",
      "the median prepush and the runs read",
      "--metric",
      "prepush_minutes",
      "--predict",
      "< 40"
    ])

    [item] = Enum.filter(Inbox.items(root), &(&1.kind == "direction"))
    item
  end

  defp findings(now, dir),
    do:
      HealthPass.findings(
        log: Path.join(dir, "none.tsv"),
        units: nil,
        verdicts: nil,
        now: now,
        config: [vitals: [minutes: 60]]
      )
      |> Enum.filter(&String.starts_with?(&1.key, "direction:"))

  defp closed(root) do
    Event
    |> Ash.Query.filter(repo_root == ^root and kind == "direction_closed")
    |> Ash.read!()
  end

  @tag scenario: "coding-loop/FR-2045/S1"
  test "coding-loop/FR-2045/S1 an unanswered direction", %{dir: dir} do
    root = repo!(dir, %{})

    item =
      send!(root, "split prepush into parallel lanes", "the median prepush is under 40 minutes")

    repo = HealthPass.repository(root)

    assert item.key == "direction:1"
    assert item.addressee == "orchestrator"
    assert item.data["metric"] == "prepush_minutes"
    assert item.data["op"] == "<"

    assert findings(DateTime.add(item.inserted_at, 50 * 60), dir) == []

    assert [finding] = findings(DateTime.add(item.inserted_at, 70 * 60), dir)
    assert finding.cause =~ "direction:1 to the #{repo} orchestrator is open 70 min"
    assert finding.cause =~ "split prepush into parallel lanes"
  end

  @tag scenario: "coding-loop/FR-2045/S2"
  test "coding-loop/FR-2045/S2 a direction closed with evidence", %{dir: dir} do
    root = repo!(dir, %{})
    send!(root, "split prepush into parallel lanes", "the median prepush is under 40 minutes")

    assert_raise Mix.Error, ~r/--read/, fn ->
      direction(root, ["close", "1", "--evidence", "median prepush 38 min"])
    end

    assert [_] = Enum.filter(Inbox.items(root), &(&1.kind == "direction"))

    direction(root, [
      "close",
      "1",
      "--evidence",
      "median prepush 38 min",
      "--read",
      "run:a1, run:b2,run:c3"
    ])

    assert [event] = closed(root)
    assert event.data["key"] == "direction:1"
    assert event.data["outcome"] == "closed"
    assert event.data["evidence"] == "median prepush 38 min"
    assert event.data["read"] == ["run:a1", "run:b2", "run:c3"]
    assert Enum.filter(Inbox.items(root), &(&1.kind == "direction")) == []
    assert findings(DateTime.add(DateTime.utc_now(), 3 * 3600), dir) == []
  end

  test "refuse needs a reason; revert and list read every direction", %{dir: dir} do
    root = repo!(dir, %{})
    send!(root, "drop the nightly proof", "no nightly unit runs")

    assert_raise Mix.Error, ~r/--reason/, fn -> direction(root, ["refuse", "1"]) end

    assert direction(root, ["refuse", "1", "--reason", "the proof guards main"]) =~
             "refused: the proof guards main"

    assert [%{data: %{"outcome" => "refused"}}] = closed(root)
    assert direction(root, ["revert", "1", "--operator", "ann"]) =~ "reverted by ann"
    assert direction(root, ["list"]) =~ "direction:1 closed"
    assert direction(root, ["list", "--open"]) == "no direction"
  end

  test "a direction's prediction is scored once when due", %{dir: dir} do
    root = repo!(dir, %{})

    Ash.create!(
      Lagrange.Loop.Store.Hold,
      %{repo_root: root, target: "all", reason: "quiet", by: "person"},
      action: :place
    )

    direction(root, [
      "send",
      "--decision",
      "split the prepush",
      "--reason",
      "prepush holds every landing",
      "--done",
      "the prepush median under 40 minutes",
      "--evidence",
      "the median prepush",
      "--metric",
      "prepush_minutes",
      "--predict",
      "< 40",
      "--source",
      "command:prepush_minutes",
      "--tool",
      "strategist"
    ])

    seams = [
      load: fn -> 4.0 end,
      cpus: 10,
      seats: fn _root -> %{"heavy_seats" => 3, "held" => []} end,
      history: fn -> [] end,
      runs: fn _root -> [] end,
      claims: fn _root -> %{} end,
      prediction_read: fn "command:prepush_minutes", _ -> {:ok, 31} end
    ]

    start = fn kind, changes, _ -> flunk("the tick started #{kind} #{inspect(changes)}") end
    now = DateTime.utc_now()

    for days <- [8, 9],
        do: tick(root, now: DateTime.add(now, days, :day), start: start, vitals: seams)

    assert [scored] = Gatehouse.Events.read(root, kind: "prediction_scored", with_test: true)
    assert scored["data"]["key"] == "direction:1"
    assert scored["data"]["author"] == "tool:strategist"
    assert scored["data"]["outcome"] == "held"
    assert scored["data"]["reverted"] == false
  end
end
