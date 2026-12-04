defmodule LagrangeAdminWeb.Pager do
  @moduledoc """
  Reads one keyset page of a query for the admin's list pages
  (`admin-console/FR-059`).
  """
  @moduledoc tier: :internal

  require Logger

  alias LagrangeAdminWeb.ItemAction

  @doc """
  One page of `limit` rows of `query` read for `actor`, after the keyset
  `after_cursor` when given: `%{rows: rows, next: cursor_or_nil, error: message_or_nil}`.
  A failed read is logged and answered, not raised.
  """
  @spec read(Ash.Query.t(), term(), pos_integer(), term()) :: %{
          rows: [struct()],
          next: term(),
          error: String.t() | nil
        }
  def read(query, actor, limit, after_cursor) do
    options = if after_cursor, do: [limit: limit, after: after_cursor], else: [limit: limit]

    case Ash.read(query, actor: actor, page: options) do
      {:ok, %{results: rows, more?: more?}} ->
        %{rows: rows, next: more? && List.last(rows).__metadata__.keyset, error: nil}

      {:error, error} ->
        Logger.error("page read failed: #{Exception.message(error)}")
        %{rows: [], next: nil, error: ItemAction.message(error)}
    end
  rescue
    error ->
      Logger.error("page read failed: #{Exception.format(:error, error, __STACKTRACE__)}")
      %{rows: [], next: nil, error: Exception.message(error)}
  end
end
