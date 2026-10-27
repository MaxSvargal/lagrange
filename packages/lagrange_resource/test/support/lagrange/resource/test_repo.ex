defmodule Lagrange.Resource.TestRepo do
  @moduledoc "The kernel suite's own repo, migrated from `priv/test_migrations`."
  use AshPostgres.Repo, otp_app: :lagrange_resource, warn_on_missing_ash_functions?: false

  def min_pg_version, do: %Version{major: 14, minor: 0, patch: 0}

  def installed_extensions, do: []
end
