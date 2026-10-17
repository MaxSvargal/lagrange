defmodule Axonn.Engine.Changes.RecordOnAttachment do
  @moduledoc """
  Writes what the run records about its environment onto its hosting
  attachment in the same transaction (`agents/FR-435`): its sandbox, its
  start or its restore. A run with no attachment records nothing there.
  """
  use Ash.Resource.Change

  alias Axonn.Engine.Changes.HoldEnvironment
  alias Axonn.Engine.Workspace

  @impl true
  def change(changeset, opts, _context) do
    fact = Keyword.fetch!(opts, :fact)

    Ash.Changeset.after_action(changeset, fn changeset, run ->
      case record(fact, changeset, run) do
        {:ok, _attachment} -> {:ok, run}
        {:error, error} -> {:error, error}
      end
    end)
  end

  defp record(:sandbox, changeset, run) do
    Workspace.record_holder_sandbox(
      run.id,
      %{
        sandbox_ref: Ash.Changeset.get_argument(changeset, :sandbox_ref),
        provisioned?: Ash.Changeset.get_argument(changeset, :provisioned_by_run?)
      },
      HoldEnvironment.holder_opts(run)
    )
  end

  defp record(:start, changeset, run) do
    Workspace.record_holder_start(
      run.id,
      %{
        start_commit_sha: Ash.Changeset.get_argument(changeset, :commit_sha),
        migrations_before: Ash.Changeset.get_argument(changeset, :migrations_before)
      },
      HoldEnvironment.holder_opts(run)
    )
  end

  defp record(:restore, changeset, run) do
    Workspace.record_holder_restore(
      run.id,
      Ash.Changeset.get_argument(changeset, :restore),
      HoldEnvironment.holder_opts(run)
    )
  end
end
