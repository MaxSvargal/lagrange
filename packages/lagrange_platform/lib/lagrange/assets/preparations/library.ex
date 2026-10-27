defmodule Lagrange.Assets.Preparations.Library do
  @moduledoc "The library's kind and search, as a filter (`studio/FR-326`)."
  @moduledoc tier: :internal
  use Ash.Resource.Preparation

  require Ash.Query

  @impl true
  def prepare(query, _opts, _context) do
    query
    |> kind(Ash.Query.get_argument(query, :kind))
    |> search(Ash.Query.get_argument(query, :q))
  end

  defp kind(query, :uploaded), do: Ash.Query.filter(query, origin == :uploaded)

  defp kind(query, :generated),
    do: Ash.Query.filter(query, origin == :generated and is_nil(variant_id))

  defp kind(query, :designs), do: Ash.Query.filter(query, not is_nil(variant_id))
  defp kind(query, :images), do: Ash.Query.filter(query, ilike(media_type, "image/%"))
  defp kind(query, _all), do: query

  defp search(query, q) when is_binary(q) do
    case String.trim(q) do
      "" ->
        query

      term ->
        pattern = "%" <> String.replace(term, ~r/([\\%_])/, "\\\\\\1") <> "%"
        Ash.Query.filter(query, ilike(filename, ^pattern) or ilike(prompt, ^pattern))
    end
  end

  defp search(query, _none), do: query
end
