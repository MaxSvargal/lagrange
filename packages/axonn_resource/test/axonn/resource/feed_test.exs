defmodule Axonn.Resource.FeedTest do
  @moduledoc "`Axonn.Resource.Feed` folds notifications by version (`platform/FR-020`)."
  use ExUnit.Case, async: true

  alias Axonn.Resource.Feed

  defmodule Row do
    @moduledoc false
    defstruct [:id, :updated_at, live?: true]
  end

  defmodule Other do
    @moduledoc false
    defstruct [:id, :updated_at]
  end

  @held_at ~U[2026-10-17 09:00:00Z]

  defp row(id, at, live? \\ true), do: %Row{id: id, updated_at: at, live?: live?}
  defp note(data), do: %Ash.Notifier.Notification{resource: data.__struct__, data: data}
  defp feed(rows), do: Feed.new(rows, keep: & &1.live?)
  defp held, do: feed([row(1, @held_at)])

  @tag subject: "platform/FR-020/fold"
  test "a notification replaces, adds, drops or leaves a row by its version" do
    newer = row(1, ~U[2026-10-17 10:00:00Z])
    added = row(2, @held_at)
    gone = row(1, ~U[2026-10-17 10:00:00Z], false)

    cases = [
      {"newer replaces", held(), note(newer), [newer]},
      {"older is ignored", held(), note(row(1, ~U[2026-10-17 08:00:00Z], false)),
       [row(1, @held_at)]},
      {"equal is ignored", held(), note(row(1, @held_at, false)), [row(1, @held_at)]},
      {"unseen is added", feed([]), note(added), [added]},
      {"refused by keep is dropped", held(), note(gone), []},
      {"a broadcast is read through", held(),
       %{__struct__: Phoenix.Socket.Broadcast, topic: "t", event: "e", payload: note(newer)},
       [newer]}
    ]

    for {label, feed, message, rows} <- cases do
      assert feed |> Feed.absorb(message) |> Feed.rows() == rows, label
    end

    dropped = Feed.absorb(held(), note(gone))
    assert dropped |> Feed.absorb(note(row(1, ~U[2026-10-17 09:30:00Z]))) |> Feed.rows() == []
  end

  @tag subject: "platform/FR-020/foreign"
  test "another resource's notification, or anything else, changes nothing" do
    assert Feed.absorb(held(), note(%Other{id: 1, updated_at: ~U[2026-10-17 10:00:00Z]})) ==
             held()

    assert Feed.absorb(held(), :noise) == held()
  end
end
