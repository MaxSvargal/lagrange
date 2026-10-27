defmodule Lagrange.Engine.Evals.Replays.Prepare do
  @moduledoc """
  Fills a replay as it is prepared (`agents/FR-284`): the golden
  set's version, the two arms (control and a treatment, the first by key
  unless one is named), the estimate, and the operator who prepared it. A
  `recorded` replay takes the golden set version and arms of the `record`
  replay it names, and estimates zero (`agents/FR-423`).
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine
  alias Lagrange.Engine.Evals.Replays

  @impl true
  def change(changeset, _opts, context) do
    changeset
    |> started_by(context.actor)
    |> fill()
  end

  defp started_by(changeset, actor) do
    if Lagrange.Resource.operator?(actor),
      do: Ash.Changeset.force_change_attribute(changeset, :started_by_id, actor.id),
      else: changeset
  end

  defp fill(changeset) do
    case Ash.Changeset.get_attribute(changeset, :recorded_from_id) do
      nil -> fill_from_set(changeset)
      source_id -> fill_from_recording(changeset, source_id)
    end
  end

  defp fill_from_recording(changeset, source_id) do
    with :recorded <- Ash.Changeset.get_attribute(changeset, :mode),
         {:ok, %{mode: :record} = source} <-
           Ash.get(Lagrange.Engine.Evals.Replay, source_id, authorize?: false),
         {:ok, set} <- golden_set(source.golden_set_id) do
      Ash.Changeset.force_change_attributes(changeset, %{
        golden_set_id: source.golden_set_id,
        golden_set_version: source.golden_set_version,
        experiment_id: source.experiment_id,
        arm_a_id: source.arm_a_id,
        arm_b_id: source.arm_b_id,
        estimate: estimate(changeset, set),
        estimated_cost_usd: Decimal.new(0)
      })
    else
      {:error, field, message} ->
        Ash.Changeset.add_error(changeset, field: field, message: message)

      _not_a_recording ->
        Ash.Changeset.add_error(changeset,
          field: :recorded_from_id,
          message: "a recorded replay names a record replay, in mode recorded"
        )
    end
  end

  defp fill_from_set(changeset) do
    golden_set_id = Ash.Changeset.get_attribute(changeset, :golden_set_id)
    experiment_id = Ash.Changeset.get_attribute(changeset, :experiment_id)

    with {:ok, set} <- golden_set(golden_set_id),
         {:ok, {a, b}} <- arms(experiment_id, Ash.Changeset.get_attribute(changeset, :arm_b_id)) do
      estimate = estimate(changeset, set)

      Ash.Changeset.force_change_attributes(changeset, %{
        golden_set_version: set.version,
        arm_a_id: a.id,
        arm_b_id: b.id,
        estimate: estimate,
        estimated_cost_usd: Decimal.from_float(estimate["cost_usd"] * 1.0)
      })
    else
      {:error, field, message} ->
        Ash.Changeset.add_error(changeset, field: field, message: message)
    end
  end

  defp estimate(changeset, set) do
    case Ash.Changeset.get_attribute(changeset, :mode) do
      :recorded ->
        %{"items" => length(set.items), "runs" => 0, "cost_usd" => 0, "basis" => "recorded"}

      _live_or_record ->
        Replays.estimate(set.items, 2)
    end
  end

  defp golden_set(id) do
    case Ash.get(Lagrange.Engine.Evals.GoldenSet, id, authorize?: false) do
      {:ok, set} -> {:ok, set}
      {:error, _missing} -> {:error, :golden_set_id, "no such golden set"}
    end
  end

  defp arms(experiment_id, arm_b_id) do
    arms = Engine.experiment_arms!(experiment_id, authorize?: false)
    {controls, treatments} = Enum.split_with(arms, & &1.control?)

    b =
      if arm_b_id,
        do: Enum.find(treatments, &(&1.id == arm_b_id)),
        else: List.first(treatments)

    case {controls, b} do
      {[a], %{} = b} ->
        {:ok, {a, b}}

      _incomplete ->
        {:error, :experiment_id,
         "a replay needs the experiment's control arm and a treatment arm"}
    end
  end
end
