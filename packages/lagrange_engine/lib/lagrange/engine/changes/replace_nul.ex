defmodule Lagrange.Engine.Changes.ReplaceNul do
  @moduledoc """
  Replaces each NUL byte with U+FFFD in the strings of the map attributes
  `attributes:` names, in keys and values at any depth (`engine/FR-550`).
  Postgres refuses NUL in `jsonb` with `22P05`, which would drop the row.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  @impl true
  def init(opts) do
    case Keyword.fetch(opts, :attributes) do
      {:ok, attributes} when is_list(attributes) -> {:ok, opts}
      _ -> {:error, "attributes: must list the map attributes to clean"}
    end
  end

  @impl true
  def change(changeset, opts, _context) do
    Enum.reduce(opts[:attributes], changeset, fn attribute, changeset ->
      case Ash.Changeset.fetch_change(changeset, attribute) do
        {:ok, value} -> Ash.Changeset.force_change_attribute(changeset, attribute, replace(value))
        :error -> changeset
      end
    end)
  end

  @impl true
  def atomic(changeset, opts, context), do: {:ok, change(changeset, opts, context)}

  @doc "`value` with every NUL in its strings, keys included, replaced by U+FFFD."
  @spec replace(term()) :: term()
  def replace(value) when is_binary(value), do: String.replace(value, <<0>>, "\uFFFD")
  def replace(value) when is_list(value), do: Enum.map(value, &replace/1)

  def replace(value) when is_map(value) and not is_struct(value),
    do: Map.new(value, fn {key, inner} -> {replace(key), replace(inner)} end)

  def replace(value), do: value
end
