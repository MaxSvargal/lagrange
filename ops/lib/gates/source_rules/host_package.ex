defmodule Ops.Gates.SourceRules.HostPackage do
  @moduledoc "`packages/lagrange_host` names no product: no `reelsberry`, no path under `apps/`, no tenant or prewarm concept (`deployment/FR-083`)."

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules

  @globs ["packages/lagrange_host/{lib,priv}/**/*", "packages/lagrange_host/{mix.exs,README.md}"]
  @product ~r/reelsberry|\bapps\/|sandbox_prewarm|(?-i:\btenant_(?!accounts\.yml))|axonn\.io|\baxonn_(?:web|admin)\b/i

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
