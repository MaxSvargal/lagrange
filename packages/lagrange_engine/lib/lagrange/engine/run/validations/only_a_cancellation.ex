defmodule Lagrange.Engine.Run.Validations.OnlyACancellation do
  @moduledoc """
  Refuses a non-cancellation as a cause for `:cancel`.

  The set is `Lagrange.Engine.TerminalCause.cancellations/0`, derived by the
  `cancelled_` prefix, so a new cancellation arrives here without a list to widen.
  `Ash.Type.Enum` has no `one_of`, so without this any cause would be accepted,
  and a run cancelled with `:verification_exhausted` would lie in its row.

  The message says the caller picked the wrong action (`:fail`), not which atoms
  would have been allowed.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  alias Lagrange.Engine.TerminalCause

  @impl true
  def init(opts), do: {:ok, opts}

  @impl true
  def validate(changeset, _opts, _context) do
    cause = Ash.Changeset.get_argument(changeset, :terminal_cause)

    if cause in TerminalCause.cancellations() do
      :ok
    else
      {:error,
       field: :terminal_cause,
       message:
         "cancelling records that something stopped this run, and %{cause} describes a run " <>
           "that ended on its own -- a run that ended that way is failed, not cancelled",
       vars: [cause: inspect(cause)]}
    end
  end
end
