defmodule Mix.Tasks.Lagrange.Rollback do
  use Boundary, classify_to: Lagrange.Platform.Migrations
  @shortdoc "Rolls the product's repo back over every layer's migrations"

  @moduledoc """
  Runs `ecto.rollback` on the product's repo with one `--migrations-path`
  for each directory of `Lagrange.Platform.Migrations.paths/1`
  (`platform/FR-329`), so a framework migration can be reverted.

      mix lagrange.rollback [--step N | --to VERSION | --all] [--migrations-path DIR ...]

  `--migrations-path`, repeatable, replaces the list.
  """
  @moduledoc tier: :public

  use Mix.Task

  @requirements ["app.config"]

  @impl Mix.Task
  def run(args),
    do: Mix.Task.rerun("ecto.rollback", Mix.Tasks.Lagrange.Migrations.ecto_args(args))
end
