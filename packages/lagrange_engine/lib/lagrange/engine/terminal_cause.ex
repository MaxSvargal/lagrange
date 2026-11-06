defmodule Lagrange.Engine.TerminalCause do
  @moduledoc """
  The closed set of causes a run can end with, shared by
  `Lagrange.Engine.Run.terminal_cause` and `Lagrange.Engine.Stage.outcome` so
  the two cannot drift into two vocabularies, with the text a person reads.

  A closed set makes "these do not collapse into one generic error" a property
  the database enforces on write.

  ## Not every cause is a failure

  `:ok` is here because a stage that finished normally has an outcome.
  `Run`'s `:fail` refuses it by validation rather than a narrower type,
  which would write the same values twice.

  The engine's own causes are declared in `Lagrange.Engine.Declaration`, a
  product's in its pipeline (`agents/FR-392`).

  ## A cause with no producer is kept

  `:sandbox_lost` has no producer today. Removing it would make its return a
  migration and erase the cause from runs that already ended that way.
  """
  @moduledoc tier: :public
  use Lagrange.Engine.Vocabulary, read: :cause_values

  # The subset `Run`'s `:cancel` accepts, derived from the vocabulary by
  # the `cancelled_` prefix or `_cancelled` suffix rather than restated: a
  # cancellation joins by being named like one.
  @doc """
  The causes that are cancellations rather than failures.

  `Lagrange.Engine.Run`'s `:cancel` action accepts exactly these.
  """
  @spec cancellations() :: [atom()]
  def cancellations do
    Enum.filter(values(), fn value ->
      name = Atom.to_string(value)
      String.starts_with?(name, "cancelled_") or String.ends_with?(name, "_cancelled")
    end)
  end

  # Read by `Lagrange.Engine.Continuation`, a product's orphaned-item read and
  # the chat, so the chat never promises a continuation the press
  # cannot deliver.
  #
  # ⚠️ Only `:stranded`. `:timeout`, `:stage_ceiling` and `:unexpected_fault`
  # are written while a stage runs: no question was open, so none can be put back.
  @recoverable [:stranded]

  @doc """
  The causes a run can be continued from:
  the platform ended it while a person's question was open. A person's ending
  is never among them.
  """
  @spec recoverable_causes() :: [atom()]
  def recoverable_causes, do: @recoverable

  @doc "Whether a run ended with `cause` can be continued."
  @spec recoverable?(atom() | nil) :: boolean()
  def recoverable?(cause), do: cause in @recoverable

  @doc """
  The cause as a phrase for the middle of a sentence: its label, lowercased, or
  "no reason was recorded" for a run that ended without one.
  """
  @spec phrase(atom() | String.t() | nil) :: String.t()
  def phrase(cause) do
    case match(cause) do
      {:ok, value} -> String.downcase(label(value))
      :error -> "no reason was recorded"
    end
  end
end
