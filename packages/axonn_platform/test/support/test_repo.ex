defmodule Axonn.Platform.TestRepo do
  @moduledoc "The repo the package's tests run on, over the shared test database (`platform/FR-008`)."
  use AshPostgres.Repo, otp_app: :axonn_platform

  @impl AshPostgres.Repo
  def installed_extensions, do: ["ash-functions", "uuid-ossp", "citext"]

  @impl AshPostgres.Repo
  def min_pg_version, do: %Version{major: 17, minor: 0, patch: 0}

  @impl Ecto.Repo
  def default_options(_operation) do
    Axonn.Owner.lookup()
    []
  end
end
