defmodule Lagrange.Engine.RouteName do
  @moduledoc """
  The routes a run or an experiment records (`agents/FR-282`): every route a
  registered pipeline declares, read from the registry at run time
  (`engine/FR-475`).
  """
  @moduledoc tier: :internal
  use Lagrange.Engine.Vocabulary, read: :route_names
end
