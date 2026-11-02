defmodule Lagrange.Platform.SuiteConnectionTest do
  @moduledoc "What `Lagrange.Platform.Suite` connects a product's repo to (`testing/FR-920`, `testing/FR-060`)."
  # Sync: Suite.prepare/2 writes the application's own environment
  use ExUnit.Case, async: false

  import LagrangeTestKit.Config, only: [with_config: 2]
  import LagrangeTestKit.Env, only: [with_env: 1]

  alias Lagrange.Platform.Suite
  alias Lagrange.TestKit.PoolSize

  defmodule Shop do
    @moduledoc false
    use Lagrange.Product

    identity do
      name("Shop")
      theme(:shop)
      currency(:usd)
    end

    names do
      test_database("shop_test")
    end
  end

  defmodule BareRepo do
    @moduledoc false
    use Lagrange.Platform.Repo, otp_app: :lagrange_kernel
  end

  @unset [
    LAGRANGE_DB_HOST: nil,
    LAGRANGE_DB_PORT: nil,
    LAGRANGE_TEST_DB_HOST: nil,
    LAGRANGE_TEST_DB_PORT: nil,
    LAGRANGE_TEST_DB_NAME: nil,
    MIX_TEST_PARTITION: nil
  ]

  setup do
    LagrangeTestKit.State.hold_global_config()
    Application.delete_env(:lagrange_kernel, BareRepo)
    with_config(:lagrange_kernel, repo: BareRepo)
    with_env(@unset)
    :ok
  end

  defp connection do
    Suite.prepare(Shop, [])
    BareRepo.config()
  end

  describe "the port" do
    @tag subject: "testing/FR-920/connects-on-the-named-servers-port"
    test "is LAGRANGE_DB_PORT beside LAGRANGE_DB_HOST" do
      with_env(LAGRANGE_DB_HOST: "db.example.test", LAGRANGE_DB_PORT: "6543")

      assert connection()[:hostname] == "db.example.test"
      assert connection()[:port] == 6543
    end

    @tag subject: "testing/FR-920/test-port-wins"
    test "is LAGRANGE_TEST_DB_PORT over LAGRANGE_DB_PORT" do
      with_env(LAGRANGE_DB_PORT: "6543", LAGRANGE_TEST_DB_PORT: "6544")

      assert connection()[:port] == 6544
    end

    @tag subject: "testing/FR-920/default-port"
    test "is 5432 when nothing names one" do
      assert connection()[:port] == 5432
    end
  end

  describe "the database" do
    @tag subject: "testing/FR-920/partition-in-test-database"
    test "carries MIX_TEST_PARTITION, so two partitions do not share one" do
      with_env(MIX_TEST_PARTITION: "2")

      assert connection()[:database] == "shop_test2"
    end

    @tag subject: "testing/FR-920/no-partition-no-suffix"
    test "is the table's name outside a partition" do
      assert connection()[:database] == "shop_test"
    end

    @tag subject: "testing/FR-920/named-database-is-whole"
    test "LAGRANGE_TEST_DB_NAME is the whole name, as the kit's named server reads it" do
      with_env(LAGRANGE_TEST_DB_NAME: "named", MIX_TEST_PARTITION: "2")

      assert connection()[:database] == "named"
    end
  end

  describe "testing/FR-060" do
    @tag scenario: "testing/FR-060/S3"
    @tag subject: "testing/FR-060/S3/the-repo-takes-the-derived-size"
    test "the repo's pool is the derived size" do
      assert connection()[:pool_size] == PoolSize.size()
    end

    @tag subject: "testing/FR-060/S3/a-configured-pool-wins"
    test "a size the product's config holds wins, as every other key does" do
      Application.put_env(:lagrange_kernel, BareRepo, pool_size: 3, database: "configured")

      assert connection()[:pool_size] == 3
      assert connection()[:database] == "configured"
    end

    @tag scenario: "testing/FR-060/S2"
    @tag subject: "testing/FR-060/S2/the-environment-overrides"
    test "LAGRANGE_TEST_POOL_SIZE overrides the derivation" do
      assert PoolSize.size(%{"LAGRANGE_TEST_POOL_SIZE" => "7"}, ["--max-cases", "6"]) == 7
    end

    @tag scenario: "testing/FR-060/S1"
    @tag subject: "testing/FR-060/S1/the-pool-follows-max-cases"
    test "the pool follows --max-cases, then LAGRANGE_MAX_CASES" do
      reserve = PoolSize.reserve()

      assert PoolSize.size(%{}, ["--max-cases", "6"]) == 6 + reserve
      assert PoolSize.size(%{"LAGRANGE_MAX_CASES" => "5"}, []) == 5 + reserve
    end
  end
end
