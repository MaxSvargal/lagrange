defmodule Lagrange.Engine.Changes.SettlePipeline do
  @moduledoc """
  Settles an admitted run's pipeline (`agents/FR-393`): the one the caller
  names, else the one that declares the caller's route, else the default. A
  named pipeline that does not declare the named route refuses the admission,
  as does a host that registers no pipeline.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.Routes

  @impl true
  def change(changeset, _opts, _context) do
    named = Ash.Changeset.get_attribute(changeset, :pipeline)
    route = Ash.Changeset.get_attribute(changeset, :route)

    cond do
      named != nil and route != nil and not Routes.declares?(named, route) ->
        Ash.Changeset.add_error(changeset,
          field: :pipeline,
          message: "the #{named} pipeline does not declare the route #{route}"
        )

      named != nil ->
        changeset

      owner = Pipelines.route_owner(route) ->
        Ash.Changeset.force_change_attribute(changeset, :pipeline, owner)

      default = Pipelines.default() ->
        Ash.Changeset.force_change_attribute(changeset, :pipeline, default)

      true ->
        Ash.Changeset.add_error(changeset, field: :pipeline, message: Pipelines.none_registered())
    end
  end
end
