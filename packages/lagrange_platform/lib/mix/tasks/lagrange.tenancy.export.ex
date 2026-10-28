defmodule Mix.Tasks.Lagrange.Tenancy.Export do
  use Boundary, classify_to: Lagrange.Tenancy
  @shortdoc "Queues an export of an organization's data"

  @moduledoc """
  Queues an export of an organization's data (`tenancy/FR-031`), as its
  owner's request does, with the same limits:

      mix lagrange.tenancy.export <tenant_id>

  The archive is stored under `exports/<tenant_id>/<export_id>/` and its link
  mailed to the organization's members.
  """
  use Mix.Task

  @requirements ["lagrange.headless", "app.start"]

  @impl Mix.Task
  def run([tenant_id]) do
    case Lagrange.Tenancy.request_export(tenant_id, authorize?: false) do
      {:ok, run} ->
        Mix.shell().info("queued export #{run.id} for #{tenant_id}")

      {:error, error} ->
        Mix.shell().error("not queued: #{Exception.message(error)}")
        exit({:shutdown, 1})
    end
  end

  def run(_args), do: Mix.raise("usage: mix lagrange.tenancy.export <tenant_id>")
end
