defmodule Lagrange.Engine.Observer do
  @moduledoc """
  What the admin's map of the agent system shows from the product
  (`agents/FR-278`, `admin-console/FR-027`), declared as its pipeline's
  `observe module` (`agents/FR-392`). Every callback is optional: a product
  with no named methods shows none.
  """
  @moduledoc tier: :extension

  alias Lagrange.Engine.Pipelines

  @doc "The worker whose queue the product's method stages run on."
  @callback method_worker() :: module()

  @doc "Each named method, as `%{name:, label:, version:}`."
  @callback methods() :: [map()]

  @doc """
  The map step's node: its `id`, the `label` and `job` it is shown with,
  and the `title` of the group it is drawn in.
  """
  @callback map_node() :: %{id: String.t(), label: String.t(), title: String.t(), job: String.t()}

  @doc """
  The registries holding the product's live processes, each with the kind
  its entries are shown as and the grant key that ties a grant to an entry.
  """
  @callback live_registries() :: [{registry :: atom(), kind :: atom(), grant_key :: atom()}]

  @doc "`{state, started_at, ended?}` for each live process of `kind`, by key."
  @callback live_states(kind :: atom(), keys :: [String.t()]) ::
              %{String.t() => {atom() | nil, DateTime.t() | nil, boolean()}}

  @optional_callbacks method_worker: 0,
                      methods: 0,
                      map_node: 0,
                      live_registries: 0,
                      live_states: 2
  @doc false
  @spec method_worker(module() | nil) :: module() | nil
  def method_worker(seam), do: Pipelines.call(seam, :method_worker, [], nil)

  @doc false
  @spec methods(module() | nil) :: [map()]
  def methods(seam), do: Pipelines.call(seam, :methods, [], [])

  @doc false
  @spec map_node(module() | nil) :: map()
  def map_node(seam), do: Pipelines.call(seam, :map_node, [], %{})

  @doc false
  @spec live_registries(module() | nil) :: [{atom(), atom(), atom()}]
  def live_registries(seam), do: Pipelines.call(seam, :live_registries, [], [])

  @doc false
  @spec live_states(module() | nil, atom(), [String.t()]) :: map()
  def live_states(seam, kind, keys), do: Pipelines.call(seam, :live_states, [kind, keys], %{})
end
