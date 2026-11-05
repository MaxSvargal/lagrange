defmodule Lagrange.Accounts.User.Changes.EndOtherSessions do
  @moduledoc """
  Ends every session of a person who changed their password but the one that
  made the change (`accounts/FR-065`).

  In the action's transaction it revokes each token stored for the person
  except the one `:session_token` names; after commit it closes the other
  sessions' bound rows and live pages with the reason `:password_changed`
  (`Lagrange.Accounts.BoundSessions.end_others/3`). Without a session token
  it ends every session, as `log_out_everywhere` does on any other password
  write. A refused change reaches neither hook.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  require Ash.Query

  alias AshAuthentication.TokenResource.Actions
  alias Lagrange.Accounts.BoundSessions
  alias Lagrange.Accounts.Token

  @impl true
  def change(changeset, _opts, _context) do
    keep =
      case BoundSessions.jti(Ash.Changeset.get_argument(changeset, :session_token)) do
        {:ok, jti} -> jti
        :error -> nil
      end

    changeset
    |> Ash.Changeset.after_action(fn _changeset, user -> revoke_others(user, keep) end)
    |> Ash.Changeset.after_transaction(fn
      _changeset, {:ok, user} = result ->
        BoundSessions.end_others(user, keep, :password_changed)
        result

      _changeset, result ->
        result
    end)
  end

  defp revoke_others(user, keep) do
    subject = AshAuthentication.user_to_subject(user)

    Token
    |> Ash.Query.filter(subject == ^subject and purpose != "revocation")
    |> except(keep)
    |> Ash.Query.select([:jti])
    |> Ash.read!(authorize?: false)
    |> Enum.reduce_while({:ok, user}, fn token, ok ->
      case Actions.revoke_jti(Token, token.jti, subject) do
        :ok -> {:cont, ok}
        {:error, error} -> {:halt, {:error, error}}
      end
    end)
  end

  defp except(query, nil), do: query
  defp except(query, jti), do: Ash.Query.filter(query, jti != ^jti)
end
