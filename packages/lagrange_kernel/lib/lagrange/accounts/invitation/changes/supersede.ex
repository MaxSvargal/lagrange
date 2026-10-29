defmodule Lagrange.Accounts.Invitation.Changes.Supersede do
  @moduledoc """
  Replaces a pending invitation with a new one. The id is the link, so a new
  link is a new row.

  In the resend's transaction, `:reissue` creates the new row with a fresh
  expiry, and the old row is expired and pointed at it. The new row is mailed
  by its `:send_invitation` effect, recorded in the same transaction.

  The update is conditional on the old row still being pending
  (`accounts/FR-035`): the page's copy of the invitation can be older than
  the row, so the `UPDATE` decides, as in `Changes.ArbitrateSingleUse`. The
  loser's transaction rolls back, taking its replacement row with it, and is
  refused with the reason the row now shows.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  require Ash.Expr

  alias Lagrange.Accounts.Invitation
  alias Lagrange.Accounts.Invitation.Refused
  alias Lagrange.Accounts.Invitation.Validations.Resendable

  @impl true
  def change(changeset, _opts, _context) do
    changeset
    |> Ash.Changeset.filter(Ash.Expr.expr(is_nil(accepted_at) and is_nil(superseded_by_id)))
    |> Ash.Changeset.before_action(&reissue/1)
    |> Ash.Changeset.after_transaction(&refuse_stale/2)
  end

  defp reissue(%{data: old} = changeset) do
    Invitation
    |> Ash.Changeset.for_create(:reissue, %{email: old.email, tenant_id: old.tenant_id},
      authorize?: false
    )
    |> Ash.create()
    |> case do
      {:ok, new} ->
        Ash.Changeset.force_change_attributes(changeset, %{
          superseded_by_id: new.id,
          expires_at: DateTime.utc_now()
        })

      {:error, error} ->
        Ash.Changeset.add_error(changeset, error)
    end
  end

  defp refuse_stale(%{data: old}, {:error, error} = result) do
    if stale_record?(error), do: {:error, refusal(old)}, else: result
  end

  defp refuse_stale(_changeset, other), do: other

  defp refusal(old) do
    reason =
      case Ash.get(Invitation, old.id, authorize?: false) do
        {:ok, current} -> Resendable.reason(current) || :superseded
        {:error, _gone} -> :superseded
      end

    Refused.exception(reason: reason, invitation_id: old.id)
  end

  defp stale_record?(%Ash.Error.Changes.StaleRecord{}), do: true

  defp stale_record?(%{errors: errors}) when is_list(errors),
    do: Enum.any?(errors, &stale_record?/1)

  defp stale_record?(_other), do: false
end
