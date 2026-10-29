defmodule Mix.Tasks.Lagrange.Tenancy.Purge do
  use Boundary, classify_to: Lagrange.Tenancy
  @shortdoc "Queues the content purge for an organization already finalized"

  @moduledoc """
  Queues `Lagrange.Tenancy.Workers.PurgeTenant` for a tenant whose row is gone
  (`tenancy/FR-015`):

      mix lagrange.tenancy.purge <tenant_id>

  For organizations finalized before the purge existed. A tenant that still
  has a row is refused: finalizing it queues its own purge.
  """
  use Mix.Task

  @requirements ["lagrange.headless", "app.start"]

  @impl Mix.Task
  def run([tenant_id]) do
    case Lagrange.Tenancy.Workers.PurgeTenant.enqueue(tenant_id) do
      {:ok, job} ->
        Mix.shell().info("queued purge job #{job.id} for #{tenant_id}")

      {:error, reason} ->
        Mix.shell().error("not queued: #{inspect(reason)}")
        exit({:shutdown, 1})
    end
  end

  def run(_args), do: Mix.raise("usage: mix lagrange.tenancy.purge <tenant_id>")
end
