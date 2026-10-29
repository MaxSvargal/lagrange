defmodule Lagrange.Accounts.Membership.Changes.BroadcastMembershipChange do
  @moduledoc """
  Publishes a membership's beginning or ending so sessions already open learn
  about it. It runs in the action, so no path that ends a membership can omit
  it.

  The two messages publish from different hooks, on purpose:

    * `:membership_withdrawn` from `after_action`, inside the transaction. A
      withdrawal announced before a rollback only halts a still-entitled
      session, the safe direction.
    * `:membership_granted` from `after_transaction` on `{:ok, _}`, after
      commit. Announced early, the receiver would re-read the pre-grant list.

  `after_transaction` follows this action's transaction only. An invitation
  acceptance calls `:grant` inside its own `after_action`, so there the
  broadcast precedes the outer commit; check this first if a stale list
  appears after acceptance.

  It publishes to the **user's** topic with `tenant_id` in the message; the
  receiver decides whether it is bound to that organization. Values come from
  `Ash.Changeset.get_attribute/2`, which works for both actions.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @messages %{
    membership_withdrawn: :membership_withdrawn,
    membership_granted: :membership_granted
  }

  @impl true
  def init(opts) do
    case Map.fetch(@messages, opts[:message]) do
      {:ok, _message} ->
        {:ok, opts}

      :error ->
        {:error,
         "message must be one of #{inspect(Map.keys(@messages))}, got: #{inspect(opts[:message])}"}
    end
  end

  @impl true
  def change(changeset, opts, _context) do
    # The two hooks are not interchangeable; see the moduledoc.
    case Map.fetch!(@messages, opts[:message]) do
      :membership_withdrawn = message ->
        Ash.Changeset.after_action(changeset, fn changeset, result ->
          publish(changeset, message)
          {:ok, result}
        end)

      :membership_granted = message ->
        Ash.Changeset.after_transaction(changeset, fn
          changeset, {:ok, result} ->
            publish(changeset, message)
            {:ok, result}

          _changeset, rolled_back ->
            rolled_back
        end)
    end
  end

  defp publish(changeset, message) do
    user_id = Ash.Changeset.get_attribute(changeset, :user_id)
    tenant_id = Ash.Changeset.get_attribute(changeset, :tenant_id)

    Phoenix.PubSub.broadcast(
      Lagrange.Platform.Config.pubsub(),
      Lagrange.Accounts.topic(user_id),
      {message, user_id, tenant_id}
    )
  end
end
