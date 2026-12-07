defmodule Lagrange.Billing.Changes.TakeBackReturned do
  @moduledoc """
  A refund of a grant also takes back the credits returned from it
  (`billing/FR-033`), so a refund still covers only unspent credits.
  """
  use Ash.Resource.Change

  require Ash.Query

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_action(changeset, fn _changeset, grant ->
      Lagrange.Billing.CreditGrant
      |> Ash.Query.filter(returned_from_id == ^grant.id and credits_left > 0)
      |> Ash.Query.set_tenant(grant.tenant_id)
      |> Ash.read!(Lagrange.Billing.CreditPacks.system())
      |> Enum.each(
        &Lagrange.Billing.take_back_credits!(
          &1,
          grant.refund_reason,
          Lagrange.Billing.CreditPacks.system()
        )
      )

      {:ok, grant}
    end)
  end
end
