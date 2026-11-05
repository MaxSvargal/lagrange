defmodule Ops.Gates.SourceRules.HostPackage do
  @moduledoc """
  `packages/lagrange_host` names no product (`deployment/FR-083`): no product's name, release
  or domain, no path under `apps/`, no prewarm concept, and none of the ids a
  product keys its own tenants by (`tenant_id`, `tenant_ref`). A tenant of the host, a
  product on the machine, is the package's own word (`deployment/FR-227`).
  """

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules

  @globs ["packages/lagrange_host/{lib,priv}/**/*", "packages/lagrange_host/{mix.exs,README.md}"]
  @product ~r/reelsberry|\bapps\/|sandbox_prewarm|\btenant_(?:id|ref)s?\b|axonn\.io|\baxonn_(?:web|admin)\b/i

  @impl true
  def rules, do: [rule(@globs)]

  @doc "The rule over `globs`, for a dry run over roles that have not moved yet."
  def rule(globs) do
    forbids(
      "host_package_names_no_product",
      globs,
      re(@product),
      "names a product; the host package is configured by the product's own data (`deployment/FR-083`)"
    )
  end
end
