defmodule Lagrange.Hosting.Beam.Gateway.Changes.ReleaseOnLoss do
  @moduledoc """
  As a gateway is marked unavailable, releases its active placements and
  queues a restart of each of their sandboxes in the same transaction, so a
  restart that cannot be queued leaves the gateway and its placements as they
  were (`sandbox/FR-281`, design D5).
  """
  use Ash.Resource.Change

  alias Lagrange.Hosting.Beam.Placements
  alias Lagrange.Hosting.Workers.RestartSandbox

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_action(changeset, fn _changeset, gateway ->
      gateway.id
      |> Placements.release_gateway()
      |> Enum.reduce_while({:ok, gateway}, fn sandbox_id, ok ->
        case restart(sandbox_id) do
          {:ok, _job} -> {:cont, ok}
          {:error, reason} -> {:halt, {:error, reason}}
        end
      end)
    end)
  end

  defp restart(sandbox_id) do
    RestartSandbox.restart(sandbox_id)
  rescue
    error -> {:error, error}
  end
end
