defmodule Lagrange.Platform.Release.Template do
  @moduledoc """
  The files that name a product suite's template database and the command
  that builds it, both in this package (`testing/FR-078`).

  A test helper passes `files/0` as `LagrangeTestKit.start/1`'s `:template` and
  the triple from `build/2` to `LagrangeTestKit.Database.mix_build/3` as its
  `:build`.
  """

  @package Path.expand("../..", __DIR__)

  @spec files() :: [Path.t()]
  def files do
    Enum.map(
      ~w(lib/lagrange/platform_release_database.ex lib/lagrange/platform_release_template.ex
         lib/mix/tasks/lagrange.db.roles.ex lib/mix/tasks/lagrange.db.own.ex lib/mix/tasks/lagrange.migrate.ex),
      &Path.join(@package, &1)
    )
  end

  @doc """
  The directory, `mix` arguments and environment that create the roles,
  migrate `migrations` and hand ownership to the app role, compiling this
  package against the caller's `deps`.
  """
  @spec build([Path.t()], Path.t()) :: {Path.t(), [String.t()], [{String.t(), String.t()}]}
  def build(migrations, deps) do
    paths = Enum.flat_map(migrations, &["--migrations-path", &1])

    {@package, ~w(do lagrange.db.roles + lagrange.migrate --quiet) ++ paths ++ ~w(+ lagrange.db.own),
     [{"MIX_DEPS_PATH", deps}]}
  end
end
