defmodule Lagrange.Accounts.Invitation.Changes.ArbitrateSingleUse do
  @moduledoc """
  Makes the database decide which of several simultaneous acceptances wins.

  `Ash.Changeset.filter/2` adds to the `UPDATE`'s `WHERE` clause, so acceptance is:

      UPDATE invitations
         SET accepted_at = $1
       WHERE id = $2
         AND accepted_at IS NULL

  Under `READ COMMITTED`, the second of two concurrent transactions blocks on
  the row lock, then re-evaluates against the committed row, matches nothing,
  and AshPostgres reports `Ash.Error.Changes.StaleRecord`. A check-then-act in
  application code would race; there is no unique key for a row transition, so
  the conditional update is the gate.

  `Lagrange.Accounts.Invitation.Changes.GrantMembership` must hook `after_action`:
  a `before_action` hook would run for the loser before the `UPDATE`.

  `StaleRecord` is translated here into `Refused{reason: :already_accepted}`,
  so a race loser and someone clicking an old link are told the same thing.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  require Ash.Expr

  alias Lagrange.Accounts.Invitation.Refused

  @impl true
  def change(changeset, _opts, _context) do
    invitation_id = changeset.data.id

    changeset
    |> Ash.Changeset.filter(Ash.Expr.expr(is_nil(accepted_at)))
    |> Ash.Changeset.after_transaction(fn _changeset, result ->
      translate(result, invitation_id)
    end)
  end

  defp translate({:error, error}, invitation_id) do
    if stale_record?(error) do
      {:error, Refused.exception(reason: :already_accepted, invitation_id: invitation_id)}
    else
      {:error, error}
    end
  end

  defp translate(other, _invitation_id), do: other

  # The `StaleRecord` arrives nested inside an error class, so search the tree.
  defp stale_record?(%Ash.Error.Changes.StaleRecord{}), do: true

  defp stale_record?(%{errors: errors}) when is_list(errors),
    do: Enum.any?(errors, &stale_record?/1)

  defp stale_record?(_other), do: false
end
