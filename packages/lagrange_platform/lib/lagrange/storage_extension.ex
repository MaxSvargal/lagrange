defmodule Lagrange.Storage.Extension do
  use Boundary, top_level?: true, check: [in: false, out: false]
  @moduledoc """
  Storage and assets as a product registers them (`platform/FR-072`). Their
  processes run under `Lagrange.Platform.Supervisor` until storage leaves the kernel.
  """
  @behaviour Lagrange.Extension

  @impl Lagrange.Extension
  def ash_domains, do: [Lagrange.Assets]
end
