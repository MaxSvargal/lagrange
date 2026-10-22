defmodule Axonn.Platform.Release.Template do
  @moduledoc """
  The files that name a product suite's template database and the command
  that builds it, both in this package (`testing/FR-078`).

  A test helper passes `files/0` as `AxonnTestKit.start/1`'s `:template` and
  the triple from `build/2` to `AxonnTestKit.Database.mix_build/3` as its
  `:build`.
  """

  @package Path.expand("../..", __DIR__)

  @spec files() :: [Path.t()]
  def files do
    Enum.map(
      ~w(lib/axonn/platform_release_database.ex lib/axonn/platform_release_template.ex
         lib/mix/tasks/axonn.db.roles.ex lib/mix/tasks/axonn.db.own.ex lib/mix/tasks/axonn.migrate.ex),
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

    {@package, ~w(do axonn.db.roles + axonn.migrate --quiet) ++ paths ++ ~w(+ axonn.db.own),
     [{"MIX_DEPS_PATH", deps}]}
  end
end
