defmodule Lagrange.Hosting.NetworkGrant.Changes.ApplyLive do
  @moduledoc """
  Enqueues `Lagrange.Hosting.Workers.ApplyEgressWorker` for every environment of the
  grant's project once a grant is written or revoked.

  In `after_action`, so the job is inserted in the action's transaction: it
  exists iff the grant change committed, including a grant made inside
  `HostRequest`'s `:allow`. The push itself runs in the job, never here, so a
  slow mechanism does not hold the transaction.

  ## ⚠️ A failed enqueue never fails the grant

  The row is the source of truth and every start composes it
  (`Lagrange.Hosting.Egress.allowed_for/1`), so an enqueue that fails is a log
  line, not a refused grant.
  """
  use Ash.Resource.Change

  require Ash.Query
  require Logger

  alias Lagrange.Hosting.Environment
  alias Lagrange.Hosting.Workers.ApplyEgressWorker

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_action(changeset, fn _changeset, grant ->
      enqueue(grant.project_ref)
      {:ok, grant}
    end)
  end

  @impl true
  def atomic(changeset, opts, context), do: {:ok, change(changeset, opts, context)}

  defp enqueue(project_ref) do
    Environment
    |> Ash.Query.filter(project_id == ^project_ref)
    |> Ash.Query.select([:id])
    |> Ash.read!(authorize?: false)
    |> Enum.each(fn %{id: id} ->
      with {:error, reason} <- ApplyEgressWorker.enqueue(id), do: skipped(project_ref, reason)
    end)
  rescue
    error -> skipped(project_ref, Exception.message(error))
  end

  defp skipped(project_ref, reason) do
    Logger.warning(
      "network grants of project #{project_ref} not queued for live apply: #{inspect(reason)}"
    )
  end
end
