defmodule Lagrange.Accounts.InboxEntry.MarkAllRead do
  @moduledoc """
  Marks every unread inbox entry of the actor in the bound organization read
  (`accounts/FR-088`), through `mark_read` as the actor, so its policy keeps
  the write to their own entries.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Actions.Implementation

  require Ash.Query

  @impl true
  def run(input, _opts, context) do
    opts = Ash.Context.to_opts(context, context: Map.take(input.context, [:tenant_id]))

    input.resource
    |> Ash.Query.filter(is_nil(read_at))
    |> Ash.bulk_update(
      :mark_read,
      %{},
      Keyword.merge(opts, strategy: [:atomic, :stream], return_errors?: true)
    )
    |> case do
      %Ash.BulkResult{status: :success} -> :ok
      %Ash.BulkResult{errors: errors} -> {:error, errors}
    end
  end
end
