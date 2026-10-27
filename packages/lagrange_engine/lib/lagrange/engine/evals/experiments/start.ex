defmodule Lagrange.Engine.Evals.Experiments.Start do
  @moduledoc """
  `Experiment.start`'s checks and lock (`agents/FR-283`).

  In the start's transaction it locks every experiment sharing a route with
  this one, in id order, and refuses when one of them is running or paused;
  it refuses without exactly one control arm and at least one treatment arm.
  After the start it writes each arm's `locked` map: the version and digest
  of each current layer at that arm's scope, and of each prompt version
  those layers name.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  require Ash.Query

  alias Lagrange.Engine.Evals.Experiment
  alias Lagrange.Engine.Evals.ExperimentArm
  alias Lagrange.Engine.Profiles.Layer
  alias Lagrange.Engine.Prompt.Version

  @impl true
  def change(changeset, _opts, _context) do
    changeset
    |> Ash.Changeset.before_action(&refuse_shared_route/1)
    |> Ash.Changeset.before_action(&require_arms/1)
    |> Ash.Changeset.after_action(fn _changeset, experiment -> lock_arms(experiment) end)
  end

  defp refuse_shared_route(%{data: experiment} = changeset) do
    routes = Enum.map(experiment.routes, &Atom.to_string/1)

    Experiment
    |> Ash.Query.filter(
      id != ^experiment.id and fragment("?::text[] && ?::text[]", routes, ^routes)
    )
    |> Ash.Query.sort(id: :asc)
    |> Ash.Query.lock("FOR UPDATE")
    |> Ash.read!(authorize?: false)
    |> Enum.find(&(&1.status in Experiment.live()))
    |> case do
      nil ->
        changeset

      other ->
        shared = Enum.join(Enum.filter(other.routes, &(&1 in experiment.routes)), ", ")

        Ash.Changeset.add_error(changeset,
          field: :routes,
          message: "experiment #{other.key} is already #{other.status} on #{shared}"
        )
    end
  end

  defp require_arms(%{data: experiment} = changeset) do
    {control, treatment} = Enum.split_with(arms(experiment), & &1.control?)

    if length(control) == 1 and treatment != [],
      do: changeset,
      else:
        Ash.Changeset.add_error(changeset,
          field: :arms,
          message: "an experiment starts with one control arm and at least one treatment arm"
        )
  end

  defp lock_arms(experiment) do
    experiment
    |> arms()
    |> Enum.reduce_while({:ok, experiment}, fn arm, acc ->
      arm
      |> Ash.Changeset.for_update(:lock, %{locked: locked(arm)}, authorize?: false)
      |> Ash.update(authorize?: false)
      |> case do
        {:ok, _arm} -> {:cont, acc}
        {:error, error} -> {:halt, {:error, error}}
      end
    end)
  end

  defp arms(experiment) do
    ExperimentArm
    |> Ash.Query.for_read(:for_experiment, %{experiment_id: experiment.id}, authorize?: false)
    |> Ash.read!(authorize?: false)
  end

  @doc "The versions an arm runs on: its current layers and the prompt versions they name."
  @spec locked(ExperimentArm.t()) :: map()
  def locked(%ExperimentArm{id: id}) do
    layers =
      Layer
      |> Ash.Query.for_read(:current, %{}, authorize?: false)
      |> Ash.Query.filter(scope_kind == :arm and scope_key == ^to_string(id))
      |> Ash.read!(authorize?: false)

    %{
      "layers" =>
        Map.new(layers, &{&1.subject, %{"version" => &1.version, "digest" => &1.digest}}),
      "prompts" => Map.new(Enum.flat_map(layers, &prompt/1))
    }
  end

  defp prompt(%Layer{subject: subject, settings: %{"prompt" => version}})
       when is_integer(version) do
    Version
    |> Ash.Query.filter(subject == ^subject and version == ^version)
    |> Ash.read_one(authorize?: false)
    |> case do
      {:ok, %{digest: digest}} -> [{subject, %{"version" => version, "digest" => digest}}]
      _missing -> [{subject, %{"version" => version, "digest" => nil}}]
    end
  end

  defp prompt(_layer), do: []
end
