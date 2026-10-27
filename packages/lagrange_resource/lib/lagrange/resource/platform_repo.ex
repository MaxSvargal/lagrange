defmodule Lagrange.Resource.PlatformRepo do
  @moduledoc """
  The one repo every persisted resource on the platform writes through, named
  by `config :lagrange_resource, :repo` (`platform/FR-004`).

  Otherwise `repo(...)` would appear once in each of 26 resource
  files and nowhere else. Twenty-six agreeing lines are not one line -- the
  failure mode is not that they disagree today, it is that pointing the platform
  at a second database means twenty-six edits, of which twenty-five landing is
  indistinguishable from twenty-six landing until something reads the wrong one.

  ## Why a fragment rather than the `Lagrange.Resource` extension

  `Lagrange.Resource` is an extension with a verifier: it reads what a resource
  declares and refuses declarations it cannot grade. This is the opposite job --
  supplying DSL a resource would otherwise write itself. A `Spark.Dsl.Fragment`
  is the construct for that, and it composes with the extension rather than
  competing with it.

  ## ⚠️ `extensions:`, not `data_layer:`

  The fragment needs AshPostgres' DSL in scope to write `postgres do` at all,
  and the obvious way to get it -- `use Spark.Dsl.Fragment, of: Ash.Resource,
  data_layer: AshPostgres.DataLayer` -- makes every adopting resource fail to
  compile. `data_layer` is a *single* extension kind, so Spark raises
  `"data_layer is being set as an option, but is also set in fragments"` rather
  than choosing one (`deps/spark/lib/spark/dsl.ex:290`). Naming the same module
  under `extensions:` puts the DSL in scope without claiming the slot, and each
  resource keeps saying `data_layer: AshPostgres.DataLayer` for itself.

  ## What the merge does and does not touch

  Fragment sections merge into the resource's own: entities are concatenated and
  options are `Keyword.merge`d (`deps/spark/lib/spark/dsl.ex:768`). So a
  resource's `table`, `custom_indexes`, `references` and `check_constraints` all
  survive intact, and only `repo` -- which no adopting resource still sets --
  arrives from here.

  ⚠️ The fragment's entities land **after** the resource's own: harmless for
  `postgres`, fatal for `policies` (see `Lagrange.Resource.OperatorAccess`).
  """
  @moduledoc tier: :extension

  use Spark.Dsl.Fragment, of: Ash.Resource, extensions: [AshPostgres.DataLayer]

  @repo Application.compile_env(:lagrange_resource, :repo)

  postgres do
    repo(@repo)
  end
end
