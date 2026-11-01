defmodule Lagrange.Engine.Run.Preparations.NoSandboxHeld do
  @moduledoc """
  Leaves out of a read the runs whose hosting attachment holds a sandbox
  (`engine/FR-435`): a sandbox is a holder, so such a run is not stranded.

  The attachment sits behind the `Lagrange.Engine.Workspace` port, so this runs after
  the query, one read per run. `Lagrange.Engine.Tenants.WithWork` lists tenants without
  it, and each tenant's pass applies it.
  """
  @moduledoc tier: :internal

  use Ash.Resource.Preparation

  alias Lagrange.Engine.RunWorkspace

  @impl true
  def prepare(query, _opts, _context) do
    query
    |> Ash.Query.ensure_selected([:tenant_id])
    |> Ash.Query.after_action(fn _query, runs ->
      {:ok, Enum.reject(runs, &RunWorkspace.sandbox_ref/1)}
    end)
  end
end
