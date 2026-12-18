defmodule Lagrange.Loop.RetentionTest do
  # protects: coding-loop/FR-10236, the loop store's hot reads use an index and
  # the daily tick removes the events, items and holds outside their windows.
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.{Repo, Retention}
  alias Lagrange.Loop.Store.{Event, Hold, Item, TaskRun}
  require Ash.Query

  @now ~U[2026-12-18 03:00:00Z]

  @indexes ~w(
    events_repo_root_change_task_seq_index events_repo_root_kind_inserted_at_index
    events_inserted_at_index events_loop_id_seq_index events_task_run_id_seq_index
    holds_repo_root_target_open_index holds_lifted_at_index
    task_runs_repo_root_state_index task_runs_loop_id_inserted_at_index
    loops_repo_root_inserted_at_index
    items_repo_root_open_index items_repo_root_key_index items_closed_at_index
  )

  defp age!(table, key, id, days),
    do:
      Repo.query!("update #{table} set inserted_at = $1 where #{key} = $2", [
        DateTime.add(@now, -days * 86_400),
        id
      ])

  defp event!(root, days, attrs \\ %{}) do
    e =
      Ash.create!(Event, Map.merge(%{repo_root: root, kind: "turn"}, attrs), action: :record)

    age!("events", "seq", e.seq, days)
    e
  end

  defp plan(sql, params) do
    Repo.query!("set local enable_seqscan = off")
    Repo.query!("explain " <> sql, params).rows |> List.flatten() |> Enum.join("\n")
  end

  @tag scenario: "coding-loop/FR-10236/S1"
  test "every store index exists" do
    %{rows: rows} =
      Repo.query!("select indexname from pg_indexes where schemaname = current_schema()")

    assert @indexes -- List.flatten(rows) == []
  end

  @tag scenario: "coding-loop/FR-10236/S1"
  test "the hot reads of each table scan an index", %{dir: dir} do
    root = repo!(dir, %{})
    for n <- 1..5, do: event!(root, 0, %{change: "c#{n}", task: "1.1", kind: "check_failed"})

    reads = [
      {"select * from events where repo_root = $1 and change = $2 and task = $3 order by seq",
       [root, "c1", "1.1"]},
      {"select * from events where repo_root = $1 and kind = $2 and inserted_at > $3",
       [root, "closed", @now]},
      {"select * from events where inserted_at < $1", [@now]},
      {"select * from holds where repo_root = $1 and target = $2 and lifted_at is null",
       [root, "all"]},
      {"select * from task_runs where repo_root = $1 and state = $2", [root, "waiting"]},
      {"select * from items where repo_root = $1 and key = $2", [root, "k"]},
      {"select * from items where repo_root = $1 and closed_at is null order by inserted_at",
       [root]},
      {"select * from loops where repo_root = $1 order by inserted_at desc", [root]}
    ]

    for {sql, params} <- reads do
      assert plan(sql, params) =~ "Index", sql
    end
  end

  @tag scenario: "coding-loop/FR-10236/S2"
  test "the tick removes what the windows no longer keep, keeping an open run's events", %{
    dir: dir
  } do
    root = repo!(dir, %{})
    old = event!(root, 20)
    fresh = event!(root, 3)

    run =
      Ash.create!(
        TaskRun,
        %{loop_id: Ash.UUID.generate(), repo_root: root, change: "c", task: "1", branch: "b"},
        action: :start,
        authorize?: false
      )

    owned = event!(root, 20, %{task_run_id: run.id})

    open =
      Ash.create!(Item, %{repo_root: root, kind: "wait", addressee: "o", reason: "r"},
        action: :open
      )

    done =
      Ash.create!(Item, %{repo_root: root, kind: "wait", addressee: "o", reason: "r"},
        action: :open
      )

    digest =
      Ash.create!(Item, %{repo_root: root, kind: "digest", addressee: "o", reason: "r"},
        action: :open
      )

    for {item, days} <- [{done, 8}, {digest, 8}] do
      Ash.update!(item, %{}, action: :close)

      Repo.query!("update items set closed_at = $1 where id = $2", [
        DateTime.add(@now, -days * 86_400),
        Ecto.UUID.dump!(item.id)
      ])
    end

    hold = Ash.create!(Hold, %{target: "all", reason: "r", by: "t"}, action: :place)
    Ash.update!(hold, %{}, action: :lift)

    Repo.query!("update holds set lifted_at = $1 where id = $2", [
      DateTime.add(@now, -15 * 86_400),
      Ecto.UUID.dump!(hold.id)
    ])

    assert Retention.prune(root, @now) == :pruned
    assert Retention.prune(root, @now) == :done

    seqs = Event |> Ash.read!() |> Enum.map(& &1.seq)
    assert fresh.seq in seqs and owned.seq in seqs and old.seq not in seqs

    ids = Item |> Ash.read!() |> Enum.map(& &1.id)
    assert open.id in ids and digest.id in ids and done.id not in ids
    assert Ash.read!(Hold) == []
  end
end
