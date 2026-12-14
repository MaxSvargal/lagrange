defmodule Lagrange.Accounts.BoundSession.Changes.EndSession do
  @moduledoc """
  Ends a bound session (`accounts/FR-066`, `accounts/FR-062`): revokes its
  token in the action's transaction, so its next request goes to sign-in,
  and after commit tells its open live pages to leave
  (`Lagrange.Accounts.BoundSessions.topic/1`) and emits
  `[:lagrange, :accounts, :binding, :ended]` with the reason.

  `:end_session` is told as `:ended_by_member`, naming the acting member;
  `:close` carries its own reason.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Accounts.BoundSessions
  alias Lagrange.Accounts.Telemetry
  alias Lagrange.Accounts.Token
  alias Lagrange.Accounts.User

  @impl true
  def change(changeset, _opts, context) do
    changeset
    |> Ash.Changeset.after_action(fn _changeset, session ->
      subject = AshAuthentication.user_to_subject(%User{id: session.user_id})

      case AshAuthentication.TokenResource.Actions.revoke_jti(Token, session.jti, subject) do
        :ok -> {:ok, session}
        {:error, error} -> {:error, error}
      end
    end)
    |> Ash.Changeset.after_transaction(fn
      changeset, {:ok, session} = result ->
        Phoenix.PubSub.broadcast(
          Lagrange.Platform.Config.pubsub(),
          BoundSessions.topic(session.jti),
          :disconnect
        )

        told(changeset, session, context)
        result

      _changeset, result ->
        result
    end)
  end

  defp told(%{action: %{name: :end_session}}, session, context) do
    ended_by = context.actor && context.actor.id
    Telemetry.binding_ended_by(session.user_id, session.tenant_id, ended_by, session.id)
  end

  defp told(changeset, session, _context) do
    reason = Ash.Changeset.get_argument(changeset, :reason)
    Telemetry.binding_ended(session.user_id, session.tenant_id, reason, session.id)
  end
end
