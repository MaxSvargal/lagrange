defmodule Mix.Tasks.Lagrange.RollbackTest do
  @moduledoc """
  `mix lagrange.rollback` and `mix lagrange.migrations` cover every layer a
  product migrates (`platform/FR-329`).
  """
  # Sync: shared_sandbox -- it commits schema_migrations rows no sandbox rolls back.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO
  import ExUnit.CaptureLog
  import LagrangeTestKit.Config, only: [with_config: 2]

  alias Lagrange.Platform.Migrations
  alias Lagrange.Platform.TestRepo
  alias Mix.Tasks.Lagrange.Migrations, as: Listing
  alias Mix.Tasks.Lagrange.Rollback

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule ShopRepo do
    use Ecto.Repo, otp_app: :fr329_shop, adapter: Ecto.Adapters.Postgres

    @impl Ecto.Repo
    def init(_type, config) do
      connection =
        Keyword.take(TestRepo.config(), [:hostname, :port, :username, :password, :database])

      {:ok, Keyword.merge(config, connection ++ [pool_size: 2])}
    end
  end

  defmodule Layer do
    @behaviour Lagrange.Extension

    @impl Lagrange.Extension
    def migrations_path, do: Lagrange.Config.get_env(:lagrange_platform, :fr329_layer)
  end

  defmodule Shop do
    use Lagrange.Product

    identity do
      name("Shop")
      currency(:usd)
    end

    extensions do
      extension(Mix.Tasks.Lagrange.RollbackTest.Layer)
    end
  end

  setup %{tmp_dir: dir} do
    n = System.unique_integer([:positive])
    own_version = 29_990_301_000_000 + 2 * n
    layer_version = own_version + 1
    app = Path.join(dir, "fr329_shop")
    own = Path.join(app, "priv/repo/migrations")
    layer = Path.join(dir, "layer/migrations")

    File.mkdir_p!(Path.join(app, "ebin"))
    File.write!(Path.join(app, "ebin/fr329_shop.app"), "{application, fr329_shop, []}.\n")
    Code.prepend_path(Path.join(app, "ebin"))

    migration(own, own_version, "open_shop", n)
    migration(layer, layer_version, "grow_layer", n)

    versions = [own_version, layer_version]
    on_exit(fn -> sql("DELETE FROM schema_migrations WHERE version = ANY($1)", [versions]) end)
    on_exit(fn -> Code.delete_path(Path.join(app, "ebin")) end)

    sql(
      "INSERT INTO schema_migrations (version, inserted_at) SELECT unnest($1::bigint[]), now()",
      [versions]
    )

    with_config(:lagrange_kernel, repo: ShopRepo, product: Shop)
    with_config(:lagrange_platform, fr329_layer: layer)

    %{own: own, own_version: own_version, layer_version: layer_version}
  end

  defp sql(statement, params) do
    {:ok, conn} =
      TestRepo.config()
      |> Keyword.take([:hostname, :port, :username, :password, :database])
      |> Postgrex.start_link()

    try do
      Postgrex.query!(conn, statement, params).rows
    after
      GenServer.stop(conn)
    end
  end

  defp migration(dir, version, name, n) do
    File.mkdir_p!(dir)

    File.write!(Path.join(dir, "#{version}_#{name}.exs"), """
    defmodule Mix.Tasks.Lagrange.RollbackTest.#{Macro.camelize(name)}#{n} do
      use Ecto.Migration

      def up, do: execute("SELECT 1")
      def down, do: execute("SELECT 1")
    end
    """)
  end

  defp applied(versions) do
    "SELECT version FROM schema_migrations WHERE version = ANY($1) ORDER BY version"
    |> sql([versions])
    |> List.flatten()
  end

  defp listing(args), do: capture_io(fn -> Listing.run(args) end)

  @tag subject: "platform/FR-329/S1"
  test "a rollback reaches a framework migration", ctx do
    capture_log(fn -> Rollback.run(["--step", "1"]) end)

    assert applied([ctx.own_version, ctx.layer_version]) == [ctx.own_version]
  end

  @tag subject: "platform/FR-329/S2"
  test "the listing names every layer's migrations", ctx do
    output = listing([])
    paths = Migrations.paths(ShopRepo)

    assert ctx.own in paths
    assert Enum.count(paths) > 2

    for path <- paths, file <- Path.wildcard(Path.join(path, "*.exs")) do
      [version, name] = file |> Path.basename(".exs") |> String.split("_", parts: 2)
      assert output =~ ~r/up\s+#{version}\s+#{name}$/m, "#{file} is missing from the listing"
    end
  end

  @tag subject: "platform/FR-329/S3"
  test "a given path replaces the list", ctx do
    output = listing(["--migrations-path", ctx.own])

    [kernel | _] =
      Path.wildcard(Application.app_dir(:lagrange_kernel, "priv/repo/migrations/*.exs"))

    [_version, kernel_name] = kernel |> Path.basename(".exs") |> String.split("_", parts: 2)

    assert output =~ ~r/up\s+#{ctx.own_version}\s+open_shop/
    refute output =~ "grow_layer"
    refute output =~ kernel_name
  end
end
