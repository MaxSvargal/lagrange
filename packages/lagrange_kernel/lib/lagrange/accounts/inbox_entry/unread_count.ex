defmodule Lagrange.Accounts.InboxEntry.UnreadCount do
  @moduledoc """
  The actor's unread inbox entries in the bound organization
  (`accounts/FR-088`). The count reads as the actor, so the read policy
  keeps it to their own entries.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Actions.Implementation

  require Ash.Query

  @impl true
  def run(input, _opts, context) do
    input.resource
    |> Ash.Query.filter(is_nil(read_at))
    |> Ash.count(Ash.Context.to_opts(context, context: Map.take(input.context, [:tenant_id])))
  end
end
