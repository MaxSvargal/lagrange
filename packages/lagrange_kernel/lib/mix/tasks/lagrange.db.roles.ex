defmodule Mix.Tasks.Lagrange.Db.Roles do
  use Boundary, classify_to: Lagrange.Platform.Migrations
  @shortdoc "Creates the product's application role and database"

  @moduledoc """
  Creates the application role and the database of the product's repo
  (`platform/FR-051`), and revokes `PUBLIC`'s `CONNECT` on it.

  ## Why this is a task and not a migration

  Migrations run *as* the application role, over a database that already exists.
  These roles have to exist before that — the repo's `:username`
  (`<app>_app`, from the product's name) is who the migration connects as. So this runs earlier, as a superuser, and is the one piece of
  setup that cannot bootstrap itself.

  ## The separation being created

  | Role | May | May not |
  |---|---|---|
  | the application role | read and write the product's tables, run migrations | create or drop databases and roles |

  Running the control plane as a superuser satisfies every test in this
  repository while violating that separation, because a superuser passes every
  check by definition. The concrete cost: a
  superuser connection still succeeds when the pool is exhausted, so testing as
  one hides a failure mode a real deployment has.

      mix lagrange.db.roles

  Idempotent: an existing role has its privileges reasserted rather than being
  left as found, so a role created by hand with the wrong attributes is
  corrected instead of silently accepted.

  The SQL lives in `Lagrange.Platform.Release.Database`, which the release calls
  too; this task only resolves the superuser and reports.
  """

  use Mix.Task

  alias Lagrange.Platform.Release.Database

  @requirements ["app.config"]

  @impl Mix.Task
  def run(_args) do
    {:ok, _} = Application.ensure_all_started(:postgrex)

    repo_config = Lagrange.Platform.Release.repo().config()
    superuser = Database.superuser_config(repo_config, default: "postgres")

    case Database.roles(superuser, repo_config) do
      {:ok, lines} ->
        Enum.each(lines, &Mix.shell().info("  " <> &1))

        Mix.shell().info("""

        Roles ready. Run `mix lagrange.db.own` after `mix ecto.migrate`.
        """)

      {:error, {:revoke_ineffective, message}} ->
        Mix.raise(message)

      {:error, reason} ->
        Mix.raise("lagrange.db.roles failed: #{format(reason)}")
    end
  end

  defp format(%{__exception__: true} = error), do: Exception.message(error)
  defp format(reason), do: inspect(reason)
end
