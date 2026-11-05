defmodule Lagrange.Engine.RunEvent.Changes.FlowWords do
  @moduledoc """
  Names the step on every event of a flow run (`engine/FR-563`): `step`,
  and `stage` and `role` with the same name until the release the engine
  `CHANGELOG.md` names, taken from the event's stage or else the run's
  current step. A run admitted for a record names it too, as
  `subject_resource` and `subject_id` (`engine/FR-557`). A key the emitter
  set is kept. Payload keys follow the emitter's: atoms when it wrote
  atoms, strings otherwise.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine.{Run, Stage}

  @impl true
  def change(changeset, _opts, _context) do
    with run_id when not is_nil(run_id) <- Ash.Changeset.get_attribute(changeset, :run_id),
         %Run{} = run <- run(changeset, run_id),
         words when words != %{} <- words(run, changeset) do
      payload = Ash.Changeset.get_attribute(changeset, :payload) || %{}
      Ash.Changeset.force_change_attribute(changeset, :payload, put_words(payload, words))
    else
      _not_a_flow_event -> changeset
    end
  end

  @fields [:id, :origin, :current_stage, :failed_stage, :subject_resource, :subject_id]

  # A parent cached by an earlier change may carry a select without these.
  defp run(changeset, run_id) do
    case Lagrange.Scope.Checks.parent(changeset, Run, run_id) do
      %Run{} = run when is_atom(run.origin) and run.origin != nil ->
        run

      _partial ->
        Run
        |> Ash.Query.do_filter(id: run_id)
        |> Ash.Query.select(@fields)
        |> Ash.read_one!(authorize?: false)
    end
  end

  defp words(run, changeset), do: Map.merge(step_words(run, changeset), subject(run))

  defp step_words(%Run{origin: :flow} = run, changeset) do
    case step(run, Ash.Changeset.get_attribute(changeset, :stage_id)) do
      nil -> %{}
      step -> %{step: step, stage: step, role: step}
    end
  end

  defp step_words(_run, _changeset), do: %{}

  defp subject(%Run{subject_resource: resource, subject_id: id}) when is_binary(resource),
    do: %{subject_resource: resource, subject_id: id}

  defp subject(_run), do: %{}

  # A finished run has no current step: its last one is the step it ended on.
  defp step(run, nil), do: name(run.current_stage || run.failed_stage || last_role(run.id))

  defp step(run, stage_id) do
    case Ash.get(Stage, stage_id, authorize?: false, not_found_error?: false) do
      {:ok, %Stage{role: role}} -> name(role)
      _unread -> name(run.current_stage)
    end
  end

  defp last_role(run_id) do
    Stage
    |> Ash.Query.do_filter(run_id: run_id)
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.Query.select([:role])
    |> Ash.Query.limit(1)
    |> Ash.read_one!(authorize?: false)
    |> case do
      %Stage{role: role} -> role
      nil -> nil
    end
  end

  defp name(nil), do: nil
  defp name(role), do: to_string(role)

  defp put_words(payload, words) do
    atoms? = payload != %{} and Enum.all?(Map.keys(payload), &is_atom/1)

    Enum.reduce(words, payload, fn {key, value}, acc ->
      key = if atoms?, do: key, else: Atom.to_string(key)

      if Map.has_key?(acc, key) or Map.has_key?(acc, flip(key)),
        do: acc,
        else: Map.put(acc, key, value)
    end)
  end

  defp flip(key) when is_atom(key), do: Atom.to_string(key)
  defp flip(key), do: String.to_existing_atom(key)
end
