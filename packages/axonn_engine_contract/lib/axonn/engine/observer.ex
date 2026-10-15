defmodule Axonn.Engine.Observer do
  @moduledoc """
  What the admin's map of the agent system shows from the product
  (`agents/FR-278`, `admin-console/FR-027`), declared as its pipeline's
  `observe module` (`agents/FR-392`). Every callback is optional: a product
  without lanes shows none.
  """

  @doc "The worker whose queue the lanes run on."
  @callback lane_worker() :: module()

  @doc "Each lane skill, as `%{name:, label:, version:}`."
  @callback lane_skills() :: [map()]

  @doc """
  The registries holding the product's live processes, each with the kind
  its entries are shown as and the grant key that ties a grant to an entry.
  """
  @callback live_registries() :: [{registry :: atom(), kind :: atom(), grant_key :: atom()}]

  @doc "`{state, started_at, ended?}` for each live process of `kind`, by key."
  @callback live_states(kind :: atom(), keys :: [String.t()]) ::
              %{String.t() => {atom() | nil, DateTime.t() | nil, boolean()}}

  @optional_callbacks lane_worker: 0, lane_skills: 0, live_registries: 0, live_states: 2
end
