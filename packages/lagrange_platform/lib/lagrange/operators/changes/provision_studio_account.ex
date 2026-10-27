defmodule Lagrange.Operators.Changes.ProvisionStudioAccount do
  @moduledoc """
  Gives a new operator its studio account in the same transaction: a
  passwordless `Lagrange.Accounts.User` in the reserved domain, a member of the
  house tenant `LinkHouseTenant` linked. It never changes a customer account,
  even one at the operator's own address.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_action(changeset, fn _changeset, operator ->
      case Lagrange.Accounts.provision_operator_account(operator.id, operator.house_tenant_id,
             authorize?: false
           ) do
        {:ok, _account} -> {:ok, operator}
        {:error, error} -> {:error, error}
      end
    end)
  end
end
