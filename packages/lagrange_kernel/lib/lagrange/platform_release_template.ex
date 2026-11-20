defmodule Lagrange.Platform.Release.Template do
  @moduledoc """
  The files that name a product suite's template database and the command
  that builds it, both in this package (`testing/FR-078`).

  A test helper passes `files/0` as `LagrangeTestKit.start/1`'s `:template` and
  the triple from `build/3` to `LagrangeTestKit.Database.mix_build/3` as its
  `:build`. The build runs in this package, under its test repo, so it hands that repo the
  role the running suite connects as (`testing/FR-921`).

  The build compiles into `_build/template`, apart from the package's `_build/test`, where
  another compile, such as a `--force` one, removes beams the build is still loading.
  Template builds hold the kit's role lock, so one writes it at a time.
  """
  @moduledoc tier: :public

  @package Path.expand("../..", __DIR__)
  @package_role "lagrange_kernel_app"
  @support Path.join(@package, "test/support/migrations")

  @spec files() :: [Path.t()]
  def files do
    Enum.map(
      ~w(lib/lagrange/platform_release_database.ex lib/lagrange/platform_release_template.ex
         lib/mix/tasks/lagrange.db.roles.ex lib/mix/tasks/lagrange.db.own.ex lib/mix/tasks/lagrange.migrate.ex),
      &Path.join(@package, &1)
    ) ++ Path.wildcard(Path.join(@support, "*.exs"))
  end

  @doc """
  The directory, `mix` arguments and environment that create the roles,
  migrate `migrations` and this package's test-support migrations, whose
  tables its test config declares, and hand ownership to the app role,
  compiling this package against the caller's `deps`. `role` is the app role the
  template holds, or `[owner: o, app: a]`: then the build connects, migrates and owns as
  the owner, and the kit grants the app role its privileges after it (`testing/FR-1182`).
  Raises when two migration files share a version, naming both.
  """
  @spec build([Path.t()], Path.t(), String.t() | keyword()) ::
          {Path.t(), [String.t()], [{String.t(), String.t()}]}
  def build(migrations, deps, role \\ @package_role) do
    migrations = Enum.uniq(Enum.map(migrations, &Path.expand/1) ++ [@support])
    unique_versions!(migrations)
    paths = Enum.flat_map(migrations, &["--migrations-path", &1])

    {@package,
     ~w(do lagrange.db.roles + lagrange.migrate --quiet) ++ paths ++ ~w(+ lagrange.db.own),
     [
       {"MIX_DEPS_PATH", deps},
       {"MIX_BUILD_PATH", Path.join(@package, "_build/template")}
     ] ++ connects_as(role)}
  end

  defp connects_as(roles) when is_list(roles),
    do: connects_as(name(Keyword.fetch!(roles, :owner)))

  defp connects_as(role), do: [{"LAGRANGE_TEST_DB_USER", role}]

  defp name(role) when is_list(role), do: Keyword.fetch!(role, :username)
  defp name(role), do: role

  defp unique_versions!(dirs) do
    files = Enum.flat_map(dirs, &Path.wildcard(Path.join(&1, "*.exs")))

    for {version, [_, _ | _] = held} <- Enum.group_by(files, &version/1), version != nil do
      raise ArgumentError,
            "migration version #{version} is held by more than one file: " <>
              Enum.join(held, " and ") <> ". Give one of them a new version."
    end
  end

  defp version(file) do
    case Regex.run(~r/^(\d+)_[_a-z0-9]+\.exs$/, Path.basename(file)) do
      [_, version] -> version
      nil -> nil
    end
  end
end
