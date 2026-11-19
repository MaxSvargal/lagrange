defmodule Lagrange.Accounts.InboxEntry.MarkAllRead do
  @moduledoc """
  Marks every unread inbox entry of the actor in the bound organization read
  (`accounts/FR-088`), through `mark_read` as the actor, so its policy keeps
  the write to their own entries. The marks are quiet; once they are done
  the person's live views are told the new count once (`accounts/FR-089`).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Actions.Implementation

  require Ash.Query

  alias Lagrange.Accounts.InboxEntry.Broadcast

  @impl true
  def run(input, _opts, context) do
    tenant_id = input.context[:tenant_id]

    opts =
      Ash.Context.to_opts(context, context: %{tenant_id: tenant_id, inbox_quiet?: true})

    input.resource
    |> Ash.Query.filter(is_nil(read_at))
    |> Ash.bulk_update(
      :mark_read,
      %{},
      Keyword.merge(opts, strategy: [:atomic, :stream], return_errors?: true)
    )
    |> case do
      %Ash.BulkResult{status: :success} ->
        Broadcast.tell(tenant_id, context.actor.id)
        :ok

      %Ash.BulkResult{errors: errors} ->
        {:error, errors}
    end
  end
end
