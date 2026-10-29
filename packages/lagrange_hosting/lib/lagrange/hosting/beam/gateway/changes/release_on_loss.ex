defmodule Lagrange.Hosting.Beam.Gateway.Changes.ReleaseOnLoss do
  @moduledoc """
  Once a gateway is marked unavailable, releases its active placements and
  queues a restart of each of their sandboxes (`sandbox/FR-281`, design D5).
  """
  use Ash.Resource.Change

  alias Lagrange.Hosting.Beam.Placements
  alias Lagrange.Hosting.Workers.RestartSandbox

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_transaction(changeset, fn
      _changeset, {:ok, gateway} ->
        for sandbox_id <- Placements.release_gateway(gateway.id) do
          {:ok, _job} = RestartSandbox.restart(sandbox_id)
        end

        {:ok, gateway}

      _changeset, error ->
        error
    end)
  end
end
