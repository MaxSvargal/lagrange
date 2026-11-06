defmodule Lagrange.Loop.Repo do
  @moduledoc """
  The loop's own database, one per machine (`coding-loop/FR-001`): runs of
  every repository on the machine, keyed by repository root and change.
  Its URL is `LAGRANGE_LOOP_DATABASE_URL`, else `ecto://localhost/lagrange_loop`.
  """
  @moduledoc tier: :internal
  use AshPostgres.Repo, otp_app: :lagrange_loop, warn_on_missing_ash_functions?: false

  @impl AshPostgres.Repo
  def installed_extensions, do: []

  @impl AshPostgres.Repo
  def min_pg_version, do: %Version{major: 14, minor: 0, patch: 0}

  @impl Ecto.Repo
  def init(_type, config) do
    url = System.get_env("LAGRANGE_LOOP_DATABASE_URL", "ecto://localhost/lagrange_loop")
    {:ok, Keyword.merge([url: url, pool_size: 4, log: false], config)}
  end
end
