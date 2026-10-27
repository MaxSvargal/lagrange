defmodule Mix.Tasks.Lagrange.Db.Own do
  use Boundary, classify_to: Lagrange.Platform.Migrations
  @shortdoc "Transfers platform table ownership to the application role"

  @moduledoc """
  Makes the application role the owner of every public table and sequence.

  ## Why ownership rather than grants

  `GRANT ALL` is not enough for two things the platform relies on:

    * `TRUNCATE ... RESTART IDENTITY` needs ownership of the table's
      **sequence**, and test cleanup uses it;
    * `ALTER TABLE` during a migration needs ownership of the table.

  The truncate case fails quietly enough that it went unnoticed until committed
  rows from one test changed the result of an unrelated one — the cleanup
  raised, a bare `rescue` swallowed it, and rows accumulated across runs.

  Run after `mix ecto.migrate`. Re-running is harmless. The SQL lives in
  `Lagrange.Platform.Release.Database`, which `Lagrange.Platform.Release.own/0`
  calls too.
  """

  use Mix.Task

  alias Lagrange.Platform.Release.Database

  @requirements ["app.config"]

  @impl Mix.Task
  def run(_args) do
    {:ok, _} = Application.ensure_all_started(:postgrex)

    repo_config = Lagrange.Platform.Release.repo().config()

    admin =
      repo_config
      |> Database.superuser_config(default: "postgres")
      |> Keyword.put(:database, repo_config[:database])

    case Database.own(admin, repo_config[:username]) do
      {:ok, line} -> Mix.shell().info(line)
      {:error, reason} -> Mix.raise("lagrange.db.own failed: #{inspect(reason)}")
    end
  end
end
