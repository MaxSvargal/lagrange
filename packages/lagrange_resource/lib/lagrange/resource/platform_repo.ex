defmodule Lagrange.Resource.PlatformRepo do
  @moduledoc """
  The one repo every persisted resource on the platform writes through, named
  by `config :lagrange_kernel, :repo` (`platform/FR-004`).

  A `Spark.Dsl.Fragment`: it supplies DSL a resource would otherwise write,
  and composes with the `Lagrange.Resource` extension.

  ⚠️ `extensions:`, not `data_layer:`: `data_layer` is a single extension kind,
  so Spark raises `"data_layer is being set as an option, but is also set in
  fragments"`. Each resource keeps `data_layer: AshPostgres.DataLayer` itself.

  Fragment sections merge into the resource's own (entities concatenated,
  options `Keyword.merge`d), so only `repo` arrives from here. The fragment's
  entities land after the resource's own: harmless for `postgres`, fatal for
  `policies` (see `Lagrange.Resource.OperatorAccess`).
  """
  @moduledoc tier: :extension

  use Spark.Dsl.Fragment, of: Ash.Resource, extensions: [AshPostgres.DataLayer]

  @repo Application.compile_env(:lagrange_kernel, :repo)

  postgres do
    repo(@repo)
  end
end
