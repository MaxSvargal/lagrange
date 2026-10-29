defmodule LagrangeAdminWeb.AgentsLive.Provenance do
  @moduledoc """
  How the agent screens say where a resolved value came from
  (`agents/FR-277`, `admin-console/FR-024`): the layer's scope, key and
  version, or the shipped default, and the plan cap that lowered it.

  Reads either form of a source: `%Lagrange.Engine.Profiles.Source{}` from a
  live `resolve/2`, or the JSON map a stage's manifest recorded. The words
  are `Lagrange.Engine.Profiles.Explain`'s, which `mix lagrange.config.resolve`
  prints too.
  """
  @moduledoc tier: :internal

  alias Lagrange.Engine.Profiles.Explain
  alias Lagrange.Engine.Profiles.Source

  @doc "One line naming a source, e.g. `tenant layer 7b0e8c56 v2`."
  @spec describe(Source.t() | map() | nil) :: String.t()
  defdelegate describe(source), to: Explain

  @doc "A resolved field's value as the screens print it."
  @spec value(term()) :: String.t()
  defdelegate value(value), to: Explain
end
