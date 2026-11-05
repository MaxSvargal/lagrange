defmodule Mix.Tasks.Lagrange.Migrate do
  use Boundary, classify_to: Lagrange.Platform.Migrations
  @shortdoc "Migrates the product's repo over every layer's migrations"

  @moduledoc """
  Runs `Lagrange.Platform.Migrations.migrate/3` for the product's repo, as the
  release's `migrate/0` does (`platform/FR-047`, `platform/FR-051`), then
  switches row-level security as configured (`platform/FR-078`).

      mix lagrange.migrate [--quiet] [--migrations-path DIR ...]

  `--migrations-path`, repeatable, replaces the repo's `migration_apps`.
  """
  @moduledoc tier: :public

  use Mix.Task

  @requirements ["app.config"]

  @impl Mix.Task
  def run(args) do
    {opts, _rest} =
      OptionParser.parse!(args,
        strict: [quiet: :boolean, no_compile: :boolean, migrations_path: :keep]
      )

    log = if opts[:quiet], do: [log: false], else: []

    paths =
      case Keyword.get_values(opts, :migrations_path) do
        [] -> nil
        paths -> paths
      end

    {:ok, _, _} =
      Ecto.Migrator.with_repo(
        Lagrange.Platform.Release.repo(),
        fn repo ->
          Lagrange.Platform.Migrations.migrate(repo, paths, log)
          Lagrange.Platform.RowLevelSecurity.apply(repo)
        end
      )

    :ok
  end
end
