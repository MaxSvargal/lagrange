defmodule Axonn.Engine.Changes.RecordRunArtifact do
  @moduledoc """
  Records the run's `type` artifact, inside the write's transaction, failing
  it on a fault (`agents/FR-435`): from the product facts the run's artifacts
  hold, with the facts the action's arguments give in their place. A
  pipeline that does not declare `type` records nothing.
  """
  use Ash.Resource.Change

  alias Axonn.Engine
  alias Axonn.Engine.Artifacts

  @facts [:brief, :render, :clients, :items, :shape, :design_request, :project_plan_id]

  @impl Ash.Resource.Change
  def change(changeset, opts, _context) do
    type = Keyword.fetch!(opts, :type)

    Ash.Changeset.after_action(changeset, fn changeset, run ->
      with {:ok, _declaration} <- Artifacts.declaration(run, type),
           source = source(run, changeset),
           {:error, reason} <- Artifacts.record_durable(source, source, type) do
        {:error,
         Ash.Error.Changes.InvalidChanges.exception(
           fields: [type],
           message: "the #{type} artifact was not recorded: #{inspect(reason)}"
         )}
      else
        _recorded_or_undeclared -> {:ok, run}
      end
    end)
  end

  @impl Ash.Resource.Change
  def atomic(changeset, opts, context), do: {:ok, change(changeset, opts, context)}

  defp source(run, changeset) do
    given =
      for fact <- @facts,
          value = Ash.Changeset.get_argument(changeset, fact),
          not is_nil(value),
          into: %{},
          do: {fact, value}

    struct(run, Map.merge(recorded(run), given))
  end

  defp recorded(run) do
    facts = run |> Engine.run_facts(authorize?: false) |> Map.take(@facts)
    Map.put(facts, :items, own_items(facts))
  end

  defp own_items(%{render: render, items: items}) when not is_nil(render), do: items
  defp own_items(%{brief: %{"items" => items}, items: items}), do: []
  defp own_items(%{items: items}), do: items
end
