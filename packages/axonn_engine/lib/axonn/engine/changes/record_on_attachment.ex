defmodule Axonn.Engine.Changes.RecordOnAttachment do
  @moduledoc """
  Writes what the run records about its environment onto its hosting
  attachment in the same transaction (`agents/FR-435`): its sandbox, its
  start or its restore. A run with no attachment records nothing there.
  `fact: :given` takes the fact from the `key` and `value` arguments
  (`agents/FR-540`).
  """
  use Ash.Resource.Change

  alias Axonn.Engine.Changes.HoldEnvironment
  alias Axonn.Engine.Workspace

  @keys [:sandbox, :start, :restore]

  @doc "The attachment facts a run may record."
  @spec keys() :: [atom()]
  def keys, do: @keys

  @impl true
  def change(changeset, opts, _context) do
    {fact, value} = fact(Keyword.fetch!(opts, :fact), changeset)

    Ash.Changeset.after_action(changeset, fn _changeset, run ->
      case record(fact, value, run) do
        {:ok, _attachment} -> {:ok, run}
        {:error, error} -> {:error, error}
      end
    end)
  end

  defp fact(:given, changeset),
    do: {Ash.Changeset.get_argument(changeset, :key), Ash.Changeset.get_argument(changeset, :value)}

  defp fact(:sandbox, changeset),
    do:
      {:sandbox,
       arguments(changeset, sandbox_ref: :sandbox_ref, provisioned?: :provisioned_by_run?)}

  defp fact(:start, changeset),
    do:
      {:start,
       arguments(changeset, start_commit_sha: :commit_sha, migrations_before: :migrations_before)}

  defp fact(:restore, changeset), do: {:restore, Ash.Changeset.get_argument(changeset, :restore)}

  defp arguments(changeset, pairs),
    do: Map.new(pairs, fn {key, name} -> {key, Ash.Changeset.get_argument(changeset, name)} end)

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
