defmodule Lagrange.Loop.DrillRepo do
  @moduledoc """
  The copy's own connection for a fault drill (`coding-loop/FR-1961`): started
  on the copy profile's database, never the loop's default repo.
  """
  @moduledoc tier: :internal
  use AshPostgres.Repo, otp_app: :lagrange_loop, warn_on_missing_ash_functions?: false

  @impl AshPostgres.Repo
  def installed_extensions, do: []

  @impl AshPostgres.Repo
  def min_pg_version, do: %Version{major: 14, minor: 0, patch: 0}
end
