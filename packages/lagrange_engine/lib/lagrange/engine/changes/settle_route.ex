defmodule Lagrange.Engine.Changes.SettleRoute do
  @moduledoc """
  Settles an admitted run's route and starting stage together
  (`agents/FR-282`): the starting stage is read from the route's table entry
  unless the caller names a later one, and a run admitted with a starting
  stage alone is on the route that stage implies, decided by `rule` for
  `backfill`. A retired role's starting stage is written as the role it reads as.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine.Routes

  @impl true
  def change(%{valid?: false} = changeset, _opts, _context), do: changeset

  def change(changeset, _opts, _context) do
    get = &Ash.Changeset.get_attribute(changeset, &1)

    changeset
    |> settle(get.(:route), get.(:starting_stage))
    |> retire(get.(:starting_stage))
  end

  defp settle(changeset, route, stage) do
    case {route, stage} do
      {nil, stage} ->
        changeset
        |> Ash.Changeset.force_change_attribute(:route, Routes.for_starting_stage(stage))
        |> default(:route_decided_by, :rule)
        |> default(:route_reason, :backfill)

      {route, nil} ->
        changeset
        |> start_at(Routes.start(get_pipeline(changeset, route), route))
        |> default(:route_decided_by, :rule)
        |> default(:route_reason, :backfill)

      {_route, _stage} ->
        changeset
        |> default(:route_decided_by, :rule)
        |> default(:route_reason, :backfill)
    end
  end

  defp retire(changeset, stage) do
    case Map.fetch(Lagrange.Engine.Pipelines.retired(), stage) do
      {:ok, {reads_as, _pass}} ->
        Ash.Changeset.force_change_attribute(changeset, :starting_stage, reads_as)

      :error ->
        changeset
    end
  end

  defp start_at(changeset, {role, _pass}),
    do: Ash.Changeset.force_change_attribute(changeset, :starting_stage, role)

  defp start_at(changeset, nil), do: changeset

  defp get_pipeline(changeset, route),
    do:
      Ash.Changeset.get_attribute(changeset, :pipeline) ||
        Lagrange.Engine.Pipelines.route_owner(route)

  defp default(changeset, field, value) do
    if is_nil(Ash.Changeset.get_attribute(changeset, field)),
      do: Ash.Changeset.force_change_attribute(changeset, field, value),
      else: changeset
  end
end
