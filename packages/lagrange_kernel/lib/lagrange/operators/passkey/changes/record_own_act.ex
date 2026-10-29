defmodule Lagrange.Operators.Passkey.Changes.RecordOwnAct do
  @moduledoc """
  Audits adding or removing an operator's passkey as an act on the operator
  (`add_passkey`, `remove_passkey`), in the action's transaction.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Operators.OwnActs

  @impl true
  def change(changeset, _opts, _context) do
    act = if changeset.action_type == :create, do: "add_passkey", else: "remove_passkey"

    Ash.Changeset.after_action(changeset, fn changeset, passkey ->
      case OwnActs.record(passkey.operator_id, act, changeset.context) do
        {:ok, _event} -> {:ok, passkey}
        {:error, error} -> {:error, error}
      end
    end)
  end
end
