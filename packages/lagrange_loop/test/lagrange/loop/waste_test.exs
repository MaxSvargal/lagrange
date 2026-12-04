defmodule Lagrange.Loop.WasteTest do
  # protects: coding-loop/FR-1667 the nightly pass records one `waste` event per
  # session of the loop accounts' transcripts changed in the last day, with the
  # change and task of its task run, adds none for a session it knows, and
  # `metrics --waste` prints the 10 sessions that weigh most.
  use Lagrange.Loop.Case,
    async: false,
    reason:
      "changes the process working directory and captures the standard error of the whole VM"

  import Lagrange.Loop.WasteFixtures

  alias Lagrange.Loop.Store.{Event, Loop, TaskRun}
  alias Lagrange.Loop.Waste

  @now ~U[2026-11-29 03:00:00Z]

  defp waste_events(kind \\ "waste"), do: Ash.read!(Event) |> Enum.filter(&(&1.kind == kind))

  defp said do
    receive do
      {:mix_shell, :info, [text]} -> [text | said()]
    after
      0 -> []
    end
  end

  defp run!(root, session) do
    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: ["c"], base: "main", kind: "code", owner: System.pid()},
        action: :start
      )

    Ash.create!(
      TaskRun,
      %{
        loop_id: loop.id,
        repo_root: root,
        change: "from-run",
        task: "2.3",
        branch: "loop/x/y",
        session_id: session
      },
      action: :start
    )
  end

  setup %{dir: dir} do
    {:ok, root: repo!(dir, %{}), homes: Path.join(dir, "homes")}
  end

  @tag scenario: "coding-loop/FR-1667/S3"
  test "one event per session with the change and task of its run", ctx do
    transcript!(ctx.homes, "dev1", "s-run", 3, at: DateTime.add(@now, -3600))
    transcript!(ctx.homes, "dev2", "s-branch", 2, at: DateTime.add(@now, -3600))
    transcript!(ctx.homes, "dev1", "s-old", 2, at: DateTime.add(@now, -3 * 86_400))
    transcript!(ctx.homes, "other", "s-other", 2, at: DateTime.add(@now, -60))
    run!(ctx.root, "s-run")

    pass = Waste.run(ctx.root, ctx.homes, now: @now, accounts: ["dev1", "dev2"])

    assert pass.drafts == []
    assert pass.recorded |> Enum.map(& &1["session"]) |> Enum.sort() == ["s-branch", "s-run"]

    by = Map.new(waste_events(), &{&1.data["session"], &1})
    assert by["s-run"].change == "from-run"
    assert by["s-run"].task == "2.3"
    assert by["s-run"].data["rounds"] == 3
    assert by["s-run"].data["account"] == "dev1"
    assert by["s-branch"].change == "some-change"
    assert by["s-branch"].task == nil
    refute Map.has_key?(by, "s-old")
    refute Map.has_key?(by, "s-other")
  end

  @tag scenario: "coding-loop/FR-1667/S3"
  test "a second pass adds none, a session that ran on adds a row, and no account list reads every home",
       ctx do
    path = transcript!(ctx.homes, "dev1", "s1", 2, at: DateTime.add(@now, -60))
    assert [_] = Waste.run(ctx.root, ctx.homes, now: @now).recorded
    assert [] = Waste.run(ctx.root, ctx.homes, now: @now).recorded
    assert length(waste_events()) == 1

    transcript!(ctx.homes, "dev1", "s1", 4, at: DateTime.add(@now, -30))
    assert File.exists?(path)
    assert [%{"rounds" => 4}] = Waste.run(ctx.root, ctx.homes, now: @now).recorded
    assert length(waste_events()) == 2

    assert [%{"rounds" => 4, "session" => "s1"}] = Waste.rows(DateTime.add(@now, -86_400 * 30))
  end

  @tag scenario: "coding-loop/FR-1965/S1"
  test "a transcript that cannot be read is named on stderr and the others are recorded", ctx do
    transcript!(ctx.homes, "dev1", "s-ok", 2, at: DateTime.add(@now, -60))
    bad = Path.join([ctx.homes, "dev1", ".claude", "projects", "-p", "s-bad.jsonl"])
    File.mkdir_p!(bad)

    stderr =
      ExUnit.CaptureIO.capture_io(:stderr, fn ->
        pass = Waste.run(ctx.root, ctx.homes, now: @now, accounts: ["dev1"])
        send(self(), {:pass, pass})
      end)

    assert_received {:pass, pass}
    assert Enum.map(pass.recorded, & &1["session"]) == ["s-ok"]
    assert stderr =~ "unread #{bad}: illegal operation on a directory"
  end

  @tag scenario: "coding-loop/FR-1667/S3"
  test "a directory with no transcripts records nothing", ctx do
    assert %{recorded: [], drafts: []} =
             Waste.run(ctx.root, Path.join(ctx.homes, "none"), now: @now)

    assert waste_events() == []
  end

  @tag scenario: "coding-loop/FR-1667/S4"
  test "the table lists the 10 sessions that weigh most, heaviest first", ctx do
    for n <- 1..12,
        do:
          row!(ctx.root, "sess-#{String.pad_leading("#{n}", 2, "0")}", @now, %{
            "weighted" => n * 100
          })

    rows = Waste.rows(DateTime.add(@now, -3600))
    assert length(rows) == 12
    assert [head | lines] = Waste.table(rows)
    assert head =~ "session"
    assert length(lines) == 10
    assert hd(lines) =~ "sess-12"
    assert List.last(lines) =~ "sess-03"
    assert hd(lines) =~ "cat (10)"
  end

  @tag scenario: "coding-loop/FR-1667/S4"
  test "metrics --waste --scan records then prints the table; --json prints rows", ctx do
    transcript!(ctx.homes, "dev1", "s-big", 5, at: DateTime.utc_now())
    transcript!(ctx.homes, "dev1", "s-small", 1, at: DateTime.utc_now())

    LagrangeTestKit.Shell.capture()

    File.cd!(ctx.root, fn ->
      Mix.Tasks.Lagrange.Loop.run([
        "metrics",
        "--waste",
        "--scan",
        ctx.homes,
        "--accounts",
        "dev1"
      ])
    end)

    lines = said()
    assert "2 sessions recorded" in lines
    table = Enum.drop_while(lines, &(not String.starts_with?(&1, "session")))
    assert [_head, first, second] = table
    assert first =~ "s-big"
    assert second =~ "s-small"

    File.cd!(ctx.root, fn -> Mix.Tasks.Lagrange.Loop.run(["metrics", "--waste", "--json"]) end)
    assert [json] = Enum.take(said(), -1)
    assert [%{"session" => "s-big"}, %{"session" => "s-small"}] = JSON.decode!(json)
  end
end
