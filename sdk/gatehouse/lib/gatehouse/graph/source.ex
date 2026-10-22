defmodule Gatehouse.Graph.Source do
  @moduledoc """
  A source of edges beyond the AST walk, listed under `graph: [sources:]`
  in `.gatehouse.exs`: `edges/2` returns `{from, to, count}` edges, and the
  optional `exports/2` adds modules to contexts' exports.
  """

  @callback edges(root :: Path.t(), graph :: keyword()) :: [Gatehouse.Graph.edge()]
  @callback exports(root :: Path.t(), graph :: keyword()) :: %{term() => [module()]}

  @optional_callbacks exports: 2
end
