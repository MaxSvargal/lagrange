defmodule Lagrange.Loop.InboxClassTest do
  # protects: coding-loop/FR-12419 a machine state is one item per repository
  # and cause; coding-loop/FR-12431 an item whose condition is over closes at the
  # next tick, whoever it is addressed to; coding-loop/FR-12432 one command settles
  # a class of items. Plain ExUnit: each scenario drives store rows through the
  # watch's tick or the command, with no input space to derive.
  use Lagrange.Loop.Case,
    async: false,
    reason: "the command runs mix lagrange.loop in the repository, which changes the process cwd"

  import ExUnit.CaptureIO

  alias Lagrange.Loop.{Inbox, Status}
  alias Lagrange.Loop.Store.{Item, TaskRun}

  @pool "/srv/loops/pool"

  defp item!(root, attrs) do
    Ash.create!(
      Item,
      Map.merge(
        %{repo_root: root, kind: "alert", addressee: "orchestrator", reason: "r"},
        Map.new(attrs)
      ),
      action: :open
    )
  end

  defp read!(item), do: Ash.get!(Item, item.id)

  defp waiting!(root, change, ask) do
    TaskRun
    |> Ash.create!(
      %{
        loop_id: parked_loop!(root, change).id,
        repo_root: root,
        change: change,
        task: "1.1",
        branch: "loop/#{change}"
      },
      action: :start
    )
    |> Ash.update!(%{ask: ask}, action: :park)
  end

  defp limited!(root, change, seconds) do
    at = DateTime.utc_now() |> DateTime.add(seconds) |> DateTime.to_iso8601()

    waiting!(root, change, "limit refused: every account is held for a usage limit until #{at}")
    Inbox.rows(root) |> Enum.find(&(&1.change == change)) |> Ash.update!(%{}, action: :escalate)
  end

  defp call(root, args) do
    File.cd!(root, fn ->
      with_io(fn ->
        try do
          Mix.Tasks.Lagrange.Loop.run(args)
          :ok
        rescue
          error in Mix.Error -> {:refused, error.message}
        end
      end)
    end)
  end

  @tag scenario: "coding-loop/FR-12419/S1"
  test "many changes that wait on one pool are one item", %{dir: dir} do
    root = Path.join(dir, "repo")

    waits = fn names, held ->
      for(c <- names, do: {c, "no free slot of #{@pool}: #{held} held by parked loops"}) ++
        for c <- ["x", "y"], do: {c, "held by loop 1a2b3c4d; it starts once that loop ends"}
    end

    names = for i <- 1..40, do: "c#{i}"
    Inbox.waits(root, waits.(names, 3))
    [pool, claim] = Enum.sort_by(Inbox.rows(root), &(-length(&1.data["changes"])))
    Inbox.waits(root, waits.(names -- ["c7"], 4))

    assert [%{id: id} = slots, %{id: held_id} = held] =
             Enum.sort_by(Inbox.rows(root), &(-length(&1.data["changes"])))

    assert {id, held_id} == {pool.id, claim.id}
    assert slots.reason =~ "39 changes: no free slot of #{@pool}: 4 held"
    assert Enum.sort(slots.data["changes"]) == Enum.sort(names -- ["c7"])
    assert Enum.sort(held.data["changes"]) == ["x", "y"]

    assert [_, block] = String.split(Status.report(root), "Waiting:\n")

    assert ["  39 changes: no free slot" <> _, "  2 changes: held by loop" <> _ | _] =
             block |> String.split("\n") |> Enum.take(2) |> Enum.sort(:desc)
  end

  @tag scenario: "coding-loop/FR-12419/S1"
  test "a change that swaps places under one cause revises its list", %{dir: dir} do
    root = Path.join(dir, "repo")
    reason = "waiting on the claim held by lane/x"
    Inbox.waits(root, [{"a", reason}])
    Inbox.waits(root, [{"b", reason}])

    assert [%{data: %{"changes" => ["b"]}}] = Inbox.rows(root)
  end

  @tag scenario: "coding-loop/FR-12431/S1"
  test "a refusal whose limit reset closes, the person's too", %{dir: dir} do
    root = repo!(dir, %{})
    over = limited!(root, "a", -60)
    later = limited!(root, "b", 3600)
    decided = limited!(root, "c", -60)

    by = %{decision: "wait", decided_by: "p", decided_surface: "cli", decided_session: nil}
    Ash.update!(decided, by, action: :decide)

    tick(root)

    assert %{closed_as: "cleared", addressee: "person"} = read!(over)
    assert read!(later).closed_at == nil
    assert read!(decided).closed_at == nil
  end

  @tag scenario: "coding-loop/FR-12431/S2"
  test "an alert on a gone scope and an ask of a gone checkout close", %{dir: dir} do
    root = repo!(dir, %{})
    file = Path.join(dir, "failed-dev1.txt")
    File.write!(file, "session-13.scope loaded failed failed 13\nsession-15.scope x\n")
    assert Lagrange.Loop.HealthPass.Units.failed_families(file) == ["session"]
    name = Lagrange.Loop.Steward.Repository.name(root)

    [gone, listed, unread] =
      for {unit, path} <- [
            {"session-12.scope", file},
            {"session", file},
            {"session-14.scope", Path.join(dir, "failed-none.txt")}
          ],
          do: item!(name, key: "alert:unit:dev1:" <> unit, evidence: path)

    away = Path.join(dir, "no-such-checkout")
    [ended, waits] = for c <- ["a", "b"], do: waiting!(away, c, "which table?")
    Ash.update!(ended, %{}, action: :abandon)

    [ask, open] =
      for run <- [ended, waits] do
        Ash.create!(
          Item,
          %{
            repo_root: away,
            kind: "ask",
            addressee: "person",
            change: run.change,
            reason: "which table?",
            target: "ask:" <> run.id
          },
          action: :hold
        )
      end

    tick(root)

    assert read!(gone).closed_as == "cleared"
    assert %{closed_as: "cleared", data: %{"closed" => "its run" <> _}} = read!(ask)
    for item <- [listed, unread, open], do: assert(read!(item).closed_at == nil)
  end

  @tag scenario: "coding-loop/FR-12432/S1"
  test "a dry run counts a class, the act settles it", %{dir: dir} do
    root = repo!(dir, %{})
    units = for n <- 1..100, do: item!(root, key: "health:unit:dev1:session-#{n}.scope")
    others = for n <- 1..5, do: item!(root, key: "health:disk:#{n}")
    run = waiting!(root, "a", "which table?")
    args = ["decide", "--match", "alert,health:unit:*", "close"]

    assert {:ok, dry} = call(root, args ++ ["--dry-run"])
    assert dry =~ "alert for orchestrator: 100"
    assert length(Regex.scan(~r/^  health:unit:dev1:session-/m, dry)) == 3
    assert Enum.all?(units, &(read!(&1).decision == nil))

    assert {:ok, out} = call(root, args ++ ["--apply"])
    assert out =~ "settled 100"

    assert Enum.all?(
             units,
             &match?(
               %{decision: "close", decided_by: <<_, _::binary>>, closed_at: %{}},
               read!(&1)
             )
           )

    assert Enum.all?(others, &(read!(&1).closed_at == nil))
    assert Ash.get!(TaskRun, run.id).state == :waiting

    assert {:ok, all} = call(root, ["decide", "--match", "*", "close", "--dry-run"])
    assert all =~ "left 1 ask"

    assert {{:refused, said}, _} = call(root, args)
    assert said =~ "--dry-run or --apply"
  end

  @tag scenario: "coding-loop/FR-12432/S2"
  test "the orchestrator's act leaves the person's items", %{dir: dir} do
    root = repo!(dir, %{})

    [person, own] =
      for to <- ~w(person orchestrator), do: item!(root, kind: "raised", addressee: to)

    assert {:ok, out} =
             call(root, ~w(decide --match raised close --apply --by orchestrator))

    assert out =~ "settled 1"
    assert out =~ "left 1 item of the person"
    assert %{decision: nil, closed_at: nil} = read!(person)
    assert %{decision: "close", closed_at: %{}} = read!(own)
  end
end
