defmodule Lagrange.Accounts.User.Changes.ProvisionOperatorAccount do
  @moduledoc """
  The body of `:provision_for_operator`: the reserved address the operator id
  names, and after the row is written a membership in the house tenant.

  The grant is an upsert, so provisioning twice leaves one membership; the
  grant's validation admits the account because it carries an `operator_id`.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Accounts.User

  @impl true
  def change(changeset, _opts, _context) do
    operator_id = Ash.Changeset.get_argument(changeset, :operator_id)
    house_tenant_id = Ash.Changeset.get_argument(changeset, :house_tenant_id)

    changeset
    |> Ash.Changeset.force_change_attribute(:email, User.operator_email(operator_id))
    |> Ash.Changeset.after_action(fn _changeset, user ->
      # Inside the operator's create on purpose: the grant's broadcast is
      # deferred to that transaction's end, which is what it should wait for.
      case Lagrange.Accounts.grant_membership(user.id, house_tenant_id,
             authorize?: false,
             context: %{warn_on_transaction_hooks?: false}
           ) do
        {:ok, _membership} -> {:ok, user}
        {:error, error} -> {:error, error}
      end
    end)
  end
end
