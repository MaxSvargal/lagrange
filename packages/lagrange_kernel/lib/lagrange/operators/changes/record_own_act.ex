defmodule Lagrange.Operators.Changes.RecordOwnAct do
  @moduledoc """
  Writes the audit entry for an act on the operator itself, named after the
  action (`create`, `enroll`, `disable`, `enable`), in the action's
  transaction: an entry that fails to write fails the act.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Operators.OwnActs

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_action(changeset, fn changeset, operator ->
      case OwnActs.record(operator.id, to_string(changeset.action.name), changeset.context) do
        {:ok, _event} -> {:ok, operator}
        {:error, error} -> {:error, error}
      end
    end)
  end
end
