defmodule Axonn.Engine.Run.Effects.RestoreRun do
  @moduledoc """
  The `:restore_run` effect (`platform/FR-021`, `agents/FR-335`): enqueues
  `Axonn.Engine.Workers.RestoreWorker` for a run whose failing end has
  committed.
  """
  @moduledoc tier: :internal
  @behaviour Axonn.Resource.Effect

  alias Axonn.Engine.Workers.RestoreWorker

  @doc "Whether `run` started from a commit it can be restored to."
  @spec restorable?(Axonn.Engine.Run.t()) :: boolean()
  def restorable?(run), do: is_binary(Axonn.Engine.RunWorkspace.start_commit_sha(run))

  @impl true
  def run(%{"id" => run_id}, _context), do: Oban.insert(RestoreWorker.job(run_id))
end
