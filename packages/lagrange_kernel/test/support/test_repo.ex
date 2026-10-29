defmodule Lagrange.Platform.TestRepo do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  The repo the package's tests run on, over the shared test database
  (`platform/FR-008`). Its connection comes from `AXONN_TEST_DB_*` (or
  `AXONN_DB_*`) under any setting the config leaves out.
  """
  use Lagrange.Platform.Repo, otp_app: :lagrange_kernel

  @impl Ecto.Repo
  def init(type, config), do: super(type, Keyword.merge(connection(), config))

  defp connection do
    [
      username: "axonn_app",
      password: System.get_env("AXONN_TEST_DB_PASSWORD", "app"),
      hostname:
        System.get_env("AXONN_TEST_DB_HOST") || System.get_env("AXONN_DB_HOST", "localhost"),
      port:
        String.to_integer(
          System.get_env("AXONN_TEST_DB_PORT") || System.get_env("AXONN_DB_PORT", "5432")
        ),
      database:
        System.get_env("AXONN_TEST_DB_NAME") ||
          "axonn_test#{System.get_env("MIX_TEST_PARTITION")}",
      pool: Ecto.Adapters.SQL.Sandbox,
      pool_size: {Lagrange.TestKit.PoolSize, :size, []},
      ownership_timeout: :infinity,
      queue_target: 5_000,
      queue_interval: 10_000
    ]
  end
end
