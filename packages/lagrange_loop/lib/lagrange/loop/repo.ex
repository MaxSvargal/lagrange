defmodule Lagrange.Loop.Repo do
  @moduledoc """
  The loop's own database, one per machine (`coding-loop/FR-001`): runs of
  every repository on the machine, keyed by repository root and change.
  Its URL is the host profile's `database` (`coding-loop/FR-140`), else
  `LAGRANGE_LOOP_DATABASE_URL`, else `ecto://localhost/lagrange_loop`.

  `mix lagrange.loop` starts it with a pool sized for the process's role
  (`coding-loop/FR-387`) and an `application_name` naming the holder
  (`coding-loop/FR-388`), as start options: Ecto puts its own `pool_size`
  default into the configuration before `init/2` runs, so only start options
  bound the pool. PostgreSQL cuts a name to 63 bytes.
  """
  @moduledoc tier: :internal
  use AshPostgres.Repo, otp_app: :lagrange_loop, warn_on_missing_ash_functions?: false

  @impl AshPostgres.Repo
  def installed_extensions, do: []

  @impl AshPostgres.Repo
  def min_pg_version, do: %Version{major: 14, minor: 0, patch: 0}

  @impl Ecto.Repo
  def init(_type, config) do
    url =
      case Lagrange.Loop.HostProfile.load(File.cwd!()) do
        {:ok, profile} ->
          profile.database

        {:error, _} ->
          System.get_env("LAGRANGE_LOOP_DATABASE_URL", "ecto://localhost/lagrange_loop")
      end

    {:ok, Keyword.merge([url: url, log: false], config)}
  end
end
