defmodule MyApp.Assistant.Nearest do
  @moduledoc """
  Orders a read by closeness in meaning to its `query` argument, the
  closest eight first, among the rows the read's policies allow.
  """
  use Ash.Resource.Preparation

  require Ash.Query
  require Ash.Sort

  @impl true
  def prepare(query, _opts, _context) do
    vector = Enum.map(Ash.Query.get_argument(query, :query), &(&1 * 1.0))

    query
    |> Ash.Query.filter(not is_nil(embedding))
    |> Ash.Query.sort([
      {Ash.Sort.expr_sort(
         fragment("(?::vector) <=> (?::float8[]::vector)", embedding, ^vector),
         :float
       ), :asc}
    ])
    |> Ash.Query.limit(8)
  end
end
