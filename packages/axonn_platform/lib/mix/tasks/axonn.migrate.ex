defmodule Mix.Tasks.Axonn.Migrate do
  use Boundary, classify_to: Axonn.Platform.Migrations
  @shortdoc "Migrates the product's repo over every layer's migrations"

  @moduledoc """
  Runs `Axonn.Platform.Migrations.migrate/3` for the product's repo, as the
  release's `migrate/0` does (`platform/FR-047`, `platform/FR-051`).

      mix axonn.migrate [--quiet] [--migrations-path DIR ...]

  `--migrations-path`, repeatable, replaces the repo's `migration_apps`.
  """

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
        Axonn.Platform.Release.repo(),
        &Axonn.Platform.Migrations.migrate(&1, paths, log)
      )

    :ok
  end
end
