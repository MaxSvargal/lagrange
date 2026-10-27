defmodule Lagrange.Engine.Changes.HoldEnvironment do
  @moduledoc """
  Attaches a starting run to the environment its admission reserved, in the
  start's transaction (`engine/FR-435`), so a second start on an occupied
  environment is refused there and leaves its run `admitted`.
  """
  @moduledoc tier: :internal
  use Ash.Resource.Change

  alias Lagrange.Engine.Workspace

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_action(changeset, fn _changeset, run ->
      attach(run)
    end)
  end

  defp attach(run) do
    opts = holder_opts(run)

    with {:ok, %{attached_at: nil, detached_at: nil}} <- Workspace.holder_attachment(run.id, opts),
         {:ok, _attachment} <- Workspace.attach_holder(run.id, %{}, opts) do
      {:ok, run}
    else
      {:ok, nil} -> {:ok, run}
      {:ok, _attached_or_detached} -> {:ok, run}
      {:error, error} -> {:error, error}
    end
  end

  @doc "The options a run's own attachment calls take: the platform's, in the run's tenant."
  @spec holder_opts(map()) :: keyword()
  def holder_opts(run), do: [authorize?: false, tenant_id: run.tenant_id]
end
