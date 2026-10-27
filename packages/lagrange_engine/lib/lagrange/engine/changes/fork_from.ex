defmodule Lagrange.Engine.Changes.ForkFrom do
  @moduledoc """
  Records a fork's source on the new thread (`agents/FR-443`), refusing a
  source run outside the named thread, tenant or project.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine
  alias Lagrange.Engine.Run

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.before_action(changeset, &record/1)
  end

  defp record(changeset) do
    thread_id = Ash.Changeset.get_argument(changeset, :source_thread_id)
    run_id = Ash.Changeset.get_argument(changeset, :source_run_id)

    case Engine.get_run(run_id, authorize?: false) do
      {:ok, %Run{} = run} ->
        if from_here?(run, thread_id, changeset) do
          changeset
          |> Ash.Changeset.force_change_attribute(:forked_from_thread_id, thread_id)
          |> Ash.Changeset.force_change_attribute(:forked_from_run_id, run_id)
        else
          refuse(changeset)
        end

      {:error, _not_found} ->
        refuse(changeset)
    end
  end

  defp from_here?(run, thread_id, changeset) do
    run.thread_id == thread_id and
      run.tenant_id == Ash.Changeset.get_attribute(changeset, :tenant_id) and
      run.project_id == Ash.Changeset.get_attribute(changeset, :project_id)
  end

  defp refuse(changeset),
    do: Ash.Changeset.add_error(changeset, field: :source_run_id, message: "cannot be forked")
end
