defmodule Lagrange.Engine.FlowSettings.Changes.CastValues do
  @moduledoc """
  Checks a settings write against its flow's schema (`engine/FR-552`): one
  error on `values` per key that is unknown, of the wrong type or outside its
  choice, naming the key; otherwise the cast values, as the row stores them.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine.Flow.Settings

  @impl true
  def change(changeset, _opts, _context) do
    flow = Ash.Changeset.get_attribute(changeset, :flow)
    values = Ash.Changeset.get_attribute(changeset, :values) || %{}

    with {:ok, module} <- Lagrange.Engine.Pipelines.fetch(flow),
         {:ok, cast} <- Settings.cast(module, values) do
      changeset
      |> Ash.Changeset.force_change_attribute(:flow, Lagrange.Engine.Pipelines.name(module))
      |> Ash.Changeset.force_change_attribute(:values, Settings.dump(module, cast))
    else
      :error ->
        Ash.Changeset.add_error(changeset, field: :flow, message: "is not a registered flow")

      {:error, errors} ->
        Enum.reduce(errors, changeset, fn {key, message}, changeset ->
          Ash.Changeset.add_error(changeset,
            field: :values,
            path: [key],
            message: "#{key} #{message}"
          )
        end)
    end
  end
end
