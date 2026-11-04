defmodule Lagrange.Resource.Feed do
  @moduledoc """
  A live set of one resource's rows, folded from its PubSub notifications
  without a read (`platform/FR-020`). A notification newer than the held row
  by `version` replaces it, or drops it when `keep` turns false; an older or
  equal one, or one of another resource, changes nothing. The version of
  every row seen is kept, dropped ones included.
  """
  @moduledoc tier: :public

  @enforce_keys [:keep, :version]
  defstruct [:resource, :keep, :version, rows: %{}, versions: %{}]

  @type t :: %__MODULE__{
          resource: module() | nil,
          keep: (struct() -> boolean()),
          version: atom(),
          rows: %{optional(term()) => struct()},
          versions: %{optional(term()) => term()}
        }

  @doc """
  The feed holding the rows `keep` accepts. Options: `keep:` (default keeps
  every row), `version:` (default `:updated_at`) and `resource:` (default the
  first row's).
  """
  @spec new([struct()], keyword()) :: t()
  def new(rows, opts \\ []) when is_list(rows) do
    feed = %__MODULE__{
      resource: Keyword.get_lazy(opts, :resource, fn -> resource_of(rows) end),
      keep: Keyword.get(opts, :keep, fn _row -> true end),
      version: Keyword.get(opts, :version, :updated_at)
    }

    Enum.reduce(rows, feed, &put(&2, &1))
  end

  @doc "Folds one notification in."
  @spec absorb(t(), term()) :: t()
  def absorb(feed, %{__struct__: Phoenix.Socket.Broadcast, payload: payload}),
    do: absorb(feed, payload)

  def absorb(
        %__MODULE__{resource: nil} = feed,
        %Ash.Notifier.Notification{resource: resource} = n
      ),
      do: absorb(%{feed | resource: resource}, n)

  def absorb(
        %__MODULE__{resource: resource} = feed,
        %Ash.Notifier.Notification{resource: resource, data: %{__struct__: resource} = row}
      ) do
    if newer?(feed, row), do: put(feed, row), else: feed
  end

  def absorb(%__MODULE__{} = feed, _other), do: feed

  @doc "The rows held, by id."
  @spec rows(t()) :: [struct()]
  def rows(%__MODULE__{rows: rows}), do: rows |> Map.values() |> Enum.sort_by(& &1.id)

  defp put(feed, row) do
    feed = %{feed | versions: Map.put(feed.versions, row.id, Map.get(row, feed.version))}

    if feed.keep.(row),
      do: %{feed | rows: Map.put(feed.rows, row.id, row)},
      else: %{feed | rows: Map.delete(feed.rows, row.id)}
  end

  defp newer?(feed, row) do
    case Map.fetch(feed.versions, row.id) do
      :error -> true
      {:ok, held} -> later?(Map.get(row, feed.version), held)
    end
  end

  defp later?(nil, _held), do: false
  defp later?(_version, nil), do: true
  defp later?(%DateTime{} = version, %DateTime{} = held), do: DateTime.after?(version, held)

  defp later?(%NaiveDateTime{} = version, %NaiveDateTime{} = held),
    do: NaiveDateTime.after?(version, held)

  defp later?(version, held), do: version > held

  defp resource_of([%{__struct__: resource} | _rows]), do: resource
  defp resource_of(_rows), do: nil
end
