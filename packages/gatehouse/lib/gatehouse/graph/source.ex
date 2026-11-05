defmodule Gatehouse.Graph.Source do
  @moduledoc """
  A source of edges beyond the AST walk, listed under `graph: [sources:]`
  in `.gatehouse.exs`: `edges/2` returns `{from, to, count}` edges, and the
  optional `exported/2` adds modules to contexts' exports.
  """
  @moduledoc tier: :extension

  @callback edges(root :: Path.t(), graph :: keyword()) :: [Gatehouse.Graph.edge()]
  @callback exported(root :: Path.t(), graph :: keyword()) :: %{term() => [module()]}

  @optional_callbacks exported: 2
end
