defmodule Lagrange.Loop.HoldExpiry do
  @moduledoc """
  The watch step that gives every hold an exit (`coding-loop/FR-10327`): a
  hold past its `until` that lifts itself is lifted, and one a person or a
  command lifts is one critical `hold-expired:` item of its repository for a
  person, closed once the hold is lifted or placed again with a later `until`.
  A hold of a change's file ends with its line and raises none.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Inbox
  alias Lagrange.Loop.Store.Hold

  @prefix "hold-expired:"

  @doc "Lifts or escalates the holds past their `until` at `now`; the number lifted."
  @spec tick(Path.t(), DateTime.t()) :: non_neg_integer()
  def tick(root, now) do
    %{records: lifted} =
      Hold
      |> Ash.Query.for_read(:active)
      |> Ash.Query.filter(until < ^now and like(lifts, "itself%"))
      |> Ash.bulk_update!(:lift, %{lifted_by: "watch"},
        strategy: [:atomic, :stream],
        return_records?: true,
        return_errors?: true
      )

    expired =
      Hold
      |> Ash.Query.for_read(:active)
      |> Ash.Query.filter(repo_root == ^root and until < ^now and by != "file")
      |> Ash.read!()

    Inbox.sync(root, @prefix, Enum.map(expired, &item/1))
    length(lifted || [])
  end

  defp item(hold) do
    %{
      kind: "alert",
      addressee: "person",
      key: @prefix <> hold.id,
      reason:
        "the hold on #{hold.target} by #{hold.by} (#{hold.reason}) passed its bound " <>
          "#{DateTime.to_iso8601(hold.until)}; lift it with `#{hold.lifts}`, or place it " <>
          "again with a later until",
      evidence: "hold #{hold.id} placed #{DateTime.to_iso8601(hold.inserted_at)}",
      data: %{"hold" => hold.id, "target" => hold.target}
    }
  end
end
