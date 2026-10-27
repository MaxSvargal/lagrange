defmodule Lagrange.Engine.Changes.RecordOnAttachment do
  @moduledoc """
  Writes the fact the `key` and `value` arguments give onto the run's
  hosting attachment in the same transaction (`agents/FR-540`): its sandbox,
  its start or its restore. A run with no attachment records nothing there.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine.Changes.HoldEnvironment
  alias Lagrange.Engine.Workspace

  @keys [:sandbox, :start, :restore]

  @doc "The attachment facts a run may record."
  @spec keys() :: [atom()]
  def keys, do: @keys

  @impl true
  def change(changeset, _opts, _context) do
    key = Ash.Changeset.get_argument(changeset, :key)
    value = Ash.Changeset.get_argument(changeset, :value)

    Ash.Changeset.after_action(changeset, fn _changeset, run ->
      case record(key, value, run) do
        {:ok, _attachment} -> {:ok, run}
        {:error, error} -> {:error, error}
      end
    end)
  end

  defp record(:sandbox, value, run) do
    Workspace.record_holder_sandbox(
      run.id,
      take(value, [:sandbox_ref, :provisioned?]),
      HoldEnvironment.holder_opts(run)
    )
  end

  defp record(:start, value, run) do
    Workspace.record_holder_start(
      run.id,
      take(value, [:start_commit_sha, :migrations_before]),
      HoldEnvironment.holder_opts(run)
    )
  end

  defp record(:restore, value, run),
    do: Workspace.record_holder_restore(run.id, value, HoldEnvironment.holder_opts(run))

  defp take(value, keys),
    do: Map.new(keys, &{&1, Map.get(value, &1, Map.get(value, Atom.to_string(&1)))})
end
