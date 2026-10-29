defmodule Lagrange.Operators.Changes.RevokeAccess do
  @moduledoc """
  Ends every session of an operator being disabled: revokes each token stored
  for it, in the action's transaction, and after commit tells its live admin
  sockets to disconnect.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Operators.Token

  @impl true
  def change(changeset, _opts, _context) do
    changeset
    |> Ash.Changeset.after_action(fn _changeset, operator ->
      subject = AshAuthentication.user_to_subject(operator)

      Token
      |> Ash.bulk_update(:revoke_all_stored_for_subject, %{subject: subject},
        strategy: [:atomic, :atomic_batches, :stream],
        authorize?: false,
        context: %{private: %{ash_authentication?: true}},
        return_errors?: true,
        stop_on_error?: true
      )
      |> case do
        %Ash.BulkResult{status: :success} -> end_studio_sessions(operator)
        %Ash.BulkResult{errors: errors} -> {:error, errors}
      end
    end)
    |> Ash.Changeset.after_transaction(fn
      _changeset, {:ok, operator} = result ->
        Phoenix.PubSub.broadcast(
          Lagrange.Platform.Config.pubsub(),
          Lagrange.Operators.socket_topic(operator.id),
          :disconnect
        )

        result

      _changeset, result ->
        result
    end)
  end

  # The operator's studio account loses its sessions and unspent handoffs too.
  defp end_studio_sessions(operator) do
    case Lagrange.Accounts.operator_account(operator.id,
           authorize?: false,
           not_found_error?: false
         ) do
      {:ok, nil} ->
        {:ok, operator}

      {:ok, account} ->
        case Lagrange.Accounts.end_operator_sessions(account, authorize?: false) do
          {:ok, _account} -> {:ok, operator}
          {:error, error} -> {:error, error}
        end

      {:error, error} ->
        {:error, error}
    end
  end
end
