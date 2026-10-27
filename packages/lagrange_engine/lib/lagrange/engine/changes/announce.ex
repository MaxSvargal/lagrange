defmodule Lagrange.Engine.Changes.Announce do
  @moduledoc """
  Puts the event a transition just committed onto the live bus, once.

  Shared by every transition that writes an event, so the fan-out has one shape.

  ⚠️ The read must sort: unsorted, a run with several rows of a kind announces
  whichever PostgreSQL returns. `:latest_for_run_of_kind` sorts `seq: :desc`.

  The event is re-read rather than carried forward: an `after_action` hook cannot
  hand anything to a later hook, and what is announced is what committed.

  Never fails the transition. The row is committed by the time this runs; only
  the fan-out can be lost, and a reconnecting subscriber reads the row from
  PostgreSQL.
  """
  @moduledoc tier: :internal

  require Logger

  alias Lagrange.Engine.Events
  alias Lagrange.Engine.RunEvent

  @doc """
  Attaches `latest/4` to `changeset` as an `after_transaction` hook.

  `run_id` and `subject` are read off the record the transition committed, so a
  change that writes a run and one that writes a gate share this without either
  having to know the other's shape.

  ⚠️ A rolled-back transition is answered unchanged and nothing is published.
  """
  @spec after_commit(Ash.Changeset.t(), atom(),
          run_id: (term() -> String.t()),
          subject: (term() -> String.t())
        ) :: Ash.Changeset.t()
  def after_commit(changeset, kind, run_id: run_id, subject: subject)
      when is_atom(kind) and is_function(run_id, 1) and is_function(subject, 1) do
    Ash.Changeset.after_transaction(changeset, fn
      _changeset, {:ok, record} = result ->
        latest(result, run_id.(record), kind, subject.(record))

      _changeset, result ->
        result
    end)
  end

  @doc """
  Publishes `run_id`'s newest event of `kind` and answers `result` unchanged.

  `subject` is the clause the warning opens with -- "run <id> terminated",
  "gate <id> opened" -- so an operator reads what happened before reading what
  could not be fanned out.

  ⚠️ Answers `result` on every path, including its own failure. The caller
  attaches this as an `after_transaction` hook, whose return value is the
  action's.
  """
  @spec latest(term(), String.t(), atom(), String.t()) :: term()
  def latest(result, run_id, kind, subject) when is_binary(run_id) and is_atom(kind) do
    case Lagrange.Engine.latest_event_for_run_of_kind(run_id, kind, authorize?: false) do
      {:ok, %RunEvent{} = event} ->
        _ = Events.publish(event)
        result

      other ->
        Logger.warning(
          "agents: #{subject} but its #{kind} event could not be fanned out: #{inspect(other)}"
        )

        result
    end
  end
end
