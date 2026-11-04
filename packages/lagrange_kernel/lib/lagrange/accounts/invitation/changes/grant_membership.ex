defmodule Lagrange.Accounts.Invitation.Changes.GrantMembership do
  @moduledoc """
  Turns an accepted invitation into a membership.

  It grants to the existing account (the actor) and never creates a user.

  `authorize?: false` because `Lagrange.Accounts.Membership` refuses creates for
  everyone but operators. The invitation is the authorization: `tenant_id` comes
  from the row this transaction claimed, and `:accept`'s policy checked the
  actor. The actor is still passed so the audit names who accepted.

  The membership notification is enqueued inside this transaction, so it
  commits and rolls back with the grant. A failed enqueue is logged and
  swallowed. It is raised here rather than on `Membership`'s `:grant`, which
  other paths also reach.

  `:grant` upserts on `(user_id, tenant_id)`, so accepting into an organization
  the user is already in yields exactly one membership.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  require Logger

  alias Lagrange.Accounts
  alias Lagrange.Accounts.User
  alias Lagrange.Accounts.Workers.NotifyMembershipWorker

  @impl true
  def change(changeset, _opts, context) do
    actor = context.actor

    Ash.Changeset.after_action(changeset, fn _changeset, invitation ->
      case grant(invitation, actor) do
        {:ok, _membership} ->
          notify(invitation, actor)
          {:ok, invitation}

        {:error, error} ->
          {:error, error}
      end
    end)
  end

  defp grant(invitation, %User{} = actor) do
    Accounts.grant_membership(actor.id, invitation.tenant_id,
      actor: actor,
      authorize?: false,
      context: %{granted_via: :invitation}
    )
  end

  defp grant(_invitation, _actor) do
    {:error,
     Ash.Error.Changes.InvalidChanges.exception(
       fields: [:accepted_at],
       message:
         "an invitation is accepted by an account, so the actor must be an " <>
           "`Lagrange.Accounts.User` (017 FR-014)"
     )}
  end

  # The worker excludes the new member from recipients itself.
  defp notify(invitation, %User{} = actor) do
    case raise_notification(invitation.tenant_id, actor.id) do
      :ok ->
        :ok

      {:error, reason} ->
        Logger.warning(
          "#{actor.id} joined #{invitation.tenant_id} but the notification could " <>
            "not be raised: #{inspect(reason)}"
        )

        :ok
    end
  end

  defp raise_notification(tenant_id, user_id) do
    case NotifyMembershipWorker.notify(tenant_id, user_id) do
      {:ok, _job} -> :ok
      {:error, reason} -> {:error, reason}
    end
  rescue
    exception -> {:error, exception}
  end
end
