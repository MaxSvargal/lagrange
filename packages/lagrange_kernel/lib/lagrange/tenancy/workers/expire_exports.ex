defmodule Lagrange.Tenancy.Workers.ExpireExports do
  @moduledoc "Removes the export archives past their 7 days (`tenancy/FR-031`)."
  @moduledoc tier: :internal
  use Oban.Worker, queue: :tenant_purge, max_attempts: 3

  @impl Oban.Worker
  def perform(_job), do: Lagrange.Tenancy.Export.remove_expired()
end
