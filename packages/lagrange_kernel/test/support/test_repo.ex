defmodule Lagrange.Platform.TestRepo do
  use Boundary, top_level?: true, check: [in: false, out: false]

  @moduledoc """
  The repo the package's tests run on, over the shared test database
  (`platform/FR-008`). Its connection comes from `LAGRANGE_TEST_DB_*`
  (`AXONN_TEST_DB_*` until 2026-12-31, or `AXONN_DB_*`) under any setting the
  config leaves out.
  """
  use Lagrange.Platform.Repo, otp_app: :lagrange_kernel

  @impl Ecto.Repo
  def init(type, config), do: super(type, Keyword.merge(connection(), config))

  defp connection do
    [
      username: test_db("USER") || "lagrange_kernel_app",
      password: test_db("PASSWORD") || "app",
      hostname: test_db("HOST") || System.get_env("AXONN_DB_HOST", "localhost"),
      port: String.to_integer(test_db("PORT") || System.get_env("AXONN_DB_PORT", "5432")),
      database:
        test_db("NAME") ||
          "axonn_test#{System.get_env("MIX_TEST_PARTITION")}",
      pool: Ecto.Adapters.SQL.Sandbox,
      pool_size: {Lagrange.TestKit.PoolSize, :size, []},
      ownership_timeout: :infinity,
      queue_target: 5_000,
      queue_interval: 10_000
    ]
  end

  defp test_db(name),
    do: System.get_env("LAGRANGE_TEST_DB_" <> name) || System.get_env("AXONN_TEST_DB_" <> name)
end
