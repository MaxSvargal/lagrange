defmodule Lagrange.Loop.Store.LoopMove do
  @moduledoc """
  The allowed moves of a loop's state (`coding-loop/FR-294`). A row with no
  outcome is `running`. A refused move records `transition_refused` and
  fails the action, writing nothing else.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  require Ash.Expr
  require Logger

  alias Lagrange.Loop.Store.{Event, Loop}

  @ends [:converged, :stalled, :refused, :failed, :stopped]
  @moves %{
    finish: %{running: [:waiting | @ends], waiting: @ends}
  }

  @impl true
  def change(changeset, _opts, _context) do
    action = changeset.action.name
    to = Ash.Changeset.get_attribute(changeset, :outcome) || :running
    from = current(changeset.data)

    if to in (get_in(@moves, [action, from]) || []) do
      changeset
      |> Ash.Changeset.filter(held(from))
      |> finished(to)
    else
      refuse(changeset, action, from, to)
    end
  end

  defp finished(changeset, to) when to in @ends,
    do: Ash.Changeset.force_change_attribute(changeset, :finished_at, DateTime.utc_now())

  defp finished(changeset, _to), do: changeset

  @doc "Finishes `loop` with `outcome`, logging a refused move; returns the loop as stored."
  def finish(loop, outcome) do
    case Ash.update(loop, %{outcome: outcome}, action: :finish) do
      {:ok, loop} ->
        loop

      {:error, error} ->
        Logger.warning("loop #{loop.id}: #{Exception.message(error)}")
        Ash.get!(Loop, loop.id)
    end
  end

  defp current(%{id: id}) do
    case Ash.get(Loop, id) do
      {:ok, %{outcome: outcome}} -> outcome || :running
      _ -> :running
    end
  end

  defp held(:running), do: Ash.Expr.expr(is_nil(outcome) or outcome == :running)
  defp held(from), do: Ash.Expr.expr(outcome == ^from)

  defp refuse(changeset, action, from, to) do
    loop = changeset.data

    Ash.create!(
      Event,
      %{
        loop_id: loop.id,
        repo_root: loop.repo_root,
        change: List.first(loop.changes || []),
        kind: "transition_refused",
        data: %{
          "loop" => loop.id,
          "from" => to_string(from),
          "to" => to_string(to),
          "action" => to_string(action)
        }
      },
      action: :record
    )

    Ash.Changeset.add_error(
      changeset,
      Ash.Error.Changes.InvalidChanges.exception(
        fields: [:outcome],
        message: "loop #{loop.id} cannot move from #{from} to #{to} by #{action}"
      )
    )
  end
end
