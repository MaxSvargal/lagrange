defmodule Lagrange.Engine.Validations.DeclaredBy do
  @moduledoc """
  Refuses a role or gate kind the run's pipeline does not declare
  (`agents/FR-394`). `fields:` lists `{attribute, :role | :gate}` pairs; the
  pipeline is the changeset's own on a run, and its run's otherwise.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Validation

  import Ecto.Query, only: [from: 2]

  alias Lagrange.Engine.Pipelines

  @impl true
  def init(opts) do
    case Keyword.fetch(opts, :fields) do
      {:ok, fields} when is_list(fields) -> {:ok, opts}
      _ -> {:error, "fields: must list {attribute, :role | :gate} pairs"}
    end
  end

  @impl true
  def validate(changeset, opts, _context) do
    changed =
      for {field, kind} <- opts[:fields],
          Ash.Changeset.changing_attribute?(changeset, field),
          value = Ash.Changeset.get_attribute(changeset, field),
          is_atom(value),
          do: {field, kind, value}

    case changed do
      [] -> :ok
      changed -> check(pipeline(changeset), changed)
    end
  end

  @impl true
  def atomic(changeset, opts, context), do: validate(changeset, opts, context)

  defp check(nil, _changed), do: :ok

  defp check(pipeline, changed) do
    case Enum.find(changed, fn {_field, kind, value} ->
           not Pipelines.declares?(pipeline, kind, value)
         end) do
      nil ->
        :ok

      {field, kind, value} ->
        {:error,
         field: field,
         message:
           "the #{Pipelines.name(pipeline)} pipeline does not declare the #{noun(kind)} #{value}",
         value: value}
    end
  end

  defp noun(:role), do: "role"
  defp noun(:gate), do: "gate kind"

  defp pipeline(%{resource: Lagrange.Engine.Run} = changeset) do
    Ash.Changeset.get_attribute(changeset, :pipeline) ||
      Pipelines.route_owner(Ash.Changeset.get_attribute(changeset, :route)) ||
      Pipelines.default()
  end

  defp pipeline(changeset) do
    case Ash.Changeset.get_attribute(changeset, :run_id) do
      nil -> nil
      run_id -> stored_pipeline(run_id)
    end
  end

  defp stored_pipeline(run_id) do
    with {:ok, id} <- Ecto.UUID.dump(run_id),
         name when is_binary(name) <-
           Lagrange.Resource.repo().one(
             from(r in "engine_runs", where: r.id == ^id, select: r.pipeline)
           ) do
      Pipelines.name(String.to_existing_atom(name))
    else
      _ -> nil
    end
  end
end
