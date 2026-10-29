defmodule Lagrange.Tenancy.Changes.BroadcastStateChange do
  @moduledoc """
  Broadcasts a tenant state change so work already in flight learns about it.

  Suspension must reach open connections, such as a mounted LiveView, not only
  new requests. Subscribers use `Lagrange.Tenancy.topic/1`.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_action(changeset, fn _changeset, tenant ->
      Phoenix.PubSub.broadcast(
        Lagrange.Platform.Config.pubsub(),
        Lagrange.Tenancy.topic(tenant.id),
        {:tenant_state_changed, tenant.id, tenant.state}
      )

      {:ok, tenant}
    end)
  end
end
