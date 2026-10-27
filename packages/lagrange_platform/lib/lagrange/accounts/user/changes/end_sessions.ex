defmodule Lagrange.Accounts.User.Changes.EndSessions do
  @moduledoc """
  Ends every session of a user whose sign-in is being locked: revokes each
  token stored for them in the action's transaction, and after commit tells
  their open LiveViews to leave.

  `Lagrange.Operators.Changes.RevokeAccess` does the same for an operator. A
  revoked token is a signed-out session here because the user's token config
  has `require_token_presence_for_authentication? true`.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Accounts.Token

  @impl true
  def change(changeset, _opts, _context) do
    changeset
    |> Ash.Changeset.after_action(fn _changeset, user ->
      Token
      |> Ash.bulk_update(
        :revoke_all_stored_for_subject,
        %{subject: AshAuthentication.user_to_subject(user)},
        strategy: [:atomic, :atomic_batches, :stream],
        authorize?: false,
        context: %{private: %{ash_authentication?: true}},
        return_errors?: true,
        stop_on_error?: true
      )
      |> case do
        %Ash.BulkResult{status: :success} -> {:ok, user}
        %Ash.BulkResult{errors: errors} -> {:error, errors}
      end
    end)
    |> Ash.Changeset.after_transaction(fn
      _changeset, {:ok, user} = result ->
        Phoenix.PubSub.broadcast(
          Lagrange.Platform.Config.pubsub(),
          Lagrange.Accounts.socket_topic(user.id),
          :disconnect
        )

        result

      _changeset, result ->
        result
    end)
  end
end
