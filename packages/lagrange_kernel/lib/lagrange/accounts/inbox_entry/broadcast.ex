defmodule Lagrange.Accounts.InboxEntry.Broadcast do
  @moduledoc """
  Tells the person's live views of a committed inbox write
  (`accounts/FR-089`), on `Lagrange.Accounts.InboxEntry.topic/2`: a kept
  entry as `{:inbox, %{entry: entry, unread: n}}`, a mark as
  `{:inbox, %{unread: n}}`. It runs after the transaction, so a write that
  rolls back is never told. `MarkAllRead` tells once for all its marks, so
  a write with `inbox_quiet?: true` in its context is not told.

  Option `entry?`: whether the message carries the entry.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  require Ash.Query

  alias Lagrange.Accounts.InboxEntry

  @impl true
  def change(changeset, opts, _context) do
    if changeset.context[:inbox_quiet?] do
      changeset
    else
      Ash.Changeset.after_transaction(changeset, fn
        _changeset, {:ok, entry} = result ->
          told = if opts[:entry?], do: %{entry: entry}, else: %{}
          tell(entry.tenant_id, entry.user_id, told)
          result

        _changeset, result ->
          result
      end)
    end
  end

  @doc "Sends the person's unread count in `tenant_id`, with `told` merged in."
  @spec tell(Ash.UUID.t(), Ash.UUID.t(), map()) :: :ok
  def tell(tenant_id, user_id, told \\ %{}) do
    case unread(tenant_id, user_id) do
      {:ok, unread} ->
        Phoenix.PubSub.broadcast(
          Lagrange.Platform.Config.pubsub(),
          InboxEntry.topic(tenant_id, user_id),
          {:inbox, Map.put(told, :unread, unread)}
        )

      {:error, _reason} ->
        :ok
    end
  end

  defp unread(tenant_id, user_id) do
    InboxEntry
    |> Ash.Query.filter(user_id == ^user_id and is_nil(read_at))
    |> Ash.count(tenant: tenant_id, authorize?: false)
  end
end
