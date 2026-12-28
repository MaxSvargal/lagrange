defmodule Lagrange.Loop.NoOutputTest do
  # protects: coding-loop/FR-578 running loops that commit nothing open
  # one health item per repository, said once, closed by a task commit.
  @moduledoc """
  On 2026-11-19 the orchestrator found two stalls that had run for days
  while `mix lagrange.loop status` said the loops were running.
  """
  use Lagrange.Loop.Case, async: false

  import ExUnit.CaptureIO

  alias Lagrange.Loop.{Inbox, Repo}
  alias Lagrange.Loop.Store.{Event, Loop}

  defp on_wait(dir),
    do: "[on_wait: \"cat >> #{dir}/on_wait.log; echo >> #{dir}/on_wait.log\""

  defp notices(dir) do
    case File.read(Path.join(dir, "on_wait.log")) do
      {:ok, text} ->
        text
        |> String.split("\n", trim: true)
        |> Enum.map(&JSON.decode!/1)
        |> Enum.filter(&(&1["kind"] == "no_output"))

      _ ->
        []
    end
  end

  # A live loop of `change` started `minutes` ago.
  defp running!(root, change, minutes) do
    loop =
      Ash.create!(
        Loop,
        %{repo_root: root, changes: [change], base: "main", kind: "code", owner: System.pid()},
        action: :start
      )

    at = DateTime.add(DateTime.utc_now(), -minutes * 60)
    Repo.query!("update loops set inserted_at = $1 where id = $2", [at, Ecto.UUID.dump!(loop.id)])
    loop
  end

  defp event!(root, loop, kind, data, minutes_ago \\ 0) do
    e =
      Ash.create!(
        Event,
        %{loop_id: loop.id, repo_root: root, change: hd(loop.changes), kind: kind, data: data},
        action: :record
      )

    at = DateTime.add(DateTime.utc_now(), -minutes_ago * 60)
    Repo.query!("update events set inserted_at = $1 where seq = $2", [at, e.seq])
  end

  defp items(root), do: for(i <- Inbox.items(root), i.kind == "no_output", do: i)

  defp warn_tick(root) do
    err = capture_io(:stderr, fn -> tick(root, now: DateTime.utc_now()) end)
    err |> String.split("\n") |> Enum.filter(&String.starts_with?(&1, "warning:"))
  end

  @changes %{"c" => planned("status: draft\n")}

  @tag scenario: "coding-loop/FR-578/S1"
  test "edits that never commit open the item", %{dir: dir} do
    root = repo!(dir, @changes, config: on_wait(dir) <> ", health: [output_minutes: 120]]")
    loop = running!(root, "c", 180)

    for n <- 1..6 do
      event!(root, loop, "task_started", %{"task" => "1.#{n}"}, 60 - n)
      event!(root, loop, "turn", %{"edited" => true}, 59 - n)
    end

    assert [warning] = warn_tick(root)
    assert warning =~ "no task commit"
    assert [item] = items(root)
    assert item.addressee == "orchestrator"
    assert item.reason =~ "loop #{String.slice(loop.id, 0, 8)} (c): last event turn"
    assert item.reason =~ "6 task starts and 6 coder turns with edits"
    assert [_] = notices(dir)

    assert [] = warn_tick(root)
    assert [_] = items(root)
    assert [_] = notices(dir)
  end

  @tag scenario: "coding-loop/FR-578/S2"
  test "a young loop or a recent commit opens nothing", %{dir: dir} do
    young = repo!(Path.join(dir, "young"), @changes, config: "[health: [output_minutes: 120]]")
    running!(young, "c", 90)

    old = repo!(Path.join(dir, "old"), @changes, config: "[health: [output_minutes: 120]]")
    loop = running!(old, "c", 300)
    event!(old, loop, "closed", %{"task" => "1.1", "commit" => "abc123"}, 100)

    assert [] = warn_tick(young)
    assert [] = warn_tick(old)
    assert items(young) == []
    assert items(old) == []
  end

  @tag scenario: "coding-loop/FR-578/S3"
  test "a commit closes the item", %{dir: dir} do
    root = repo!(dir, @changes, config: on_wait(dir) <> ", health: [output_minutes: 120]]")
    loop = running!(root, "c", 180)
    event!(root, loop, "slot_wait", %{}, 30)

    assert [_] = warn_tick(root)
    assert [_] = items(root)

    event!(root, loop, "closed", %{"task" => "1.1", "commit" => "def456"})
    assert [] = warn_tick(root)
    assert items(root) == []
    assert [_] = notices(dir)
  end

  @tag scenario: "coding-loop/FR-12303/S2"
  test "a loop that waits for a check seat is no loop without output", %{dir: dir} do
    changes = %{"c" => planned("status: draft\n"), "d" => planned("status: draft\n")}
    root = repo!(dir, changes, config: "[health: [output_minutes: 120]]")
    waits = running!(root, "c", 180)
    event!(root, waits, "seat_wait", %{"place" => 3, "reason" => "every seat is busy"}, 66)

    assert [] = warn_tick(root)
    assert items(root) == []

    idle = running!(root, "d", 180)
    event!(root, idle, "turn", %{}, 70)
    assert [warning] = warn_tick(root)
    assert warning =~ "1 loops ran"
    assert [item] = items(root)
    assert item.reason =~ "loop #{String.slice(idle.id, 0, 8)} (d): last event turn"

    assert item.reason =~
             "loop #{String.slice(waits.id, 0, 8)} (c) waits for a check seat for 66 min, queued 3"
  end

  test "output_minutes: nil opens no item", %{dir: dir} do
    root = repo!(dir, @changes, config: "[health: [output_minutes: nil]]")
    running!(root, "c", 600)

    assert [] = warn_tick(root)
    assert items(root) == []
  end

  test "a later tick refreshes the figures of the open item, said once", %{dir: dir} do
    root = repo!(dir, @changes, config: on_wait(dir) <> ", health: [output_minutes: 120]]")
    loop = running!(root, "c", 180)
    event!(root, loop, "task_started", %{"task" => "1.1"}, 50)

    assert [_] = warn_tick(root)
    assert [item] = items(root)
    assert item.reason =~ "1 task starts and 0 coder turns with edits"

    event!(root, loop, "task_started", %{"task" => "1.2"}, 10)
    event!(root, loop, "turn", %{"edited" => true}, 5)

    assert [] = warn_tick(root)
    assert [refreshed] = items(root)
    assert refreshed.id == item.id
    assert refreshed.reason =~ "2 task starts and 1 coder turns with edits"
    assert refreshed.data["starts"] == 2 and refreshed.data["edited"] == 1
    assert [_] = notices(dir)
  end
end
