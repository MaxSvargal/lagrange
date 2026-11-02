defmodule Lagrange.Product.UpgradeLayoutTest do
  @moduledoc "What the upgrade to the one connection does to a product's sources."
  # Sync: node_cwd -- the upgrade reads the product from the working directory, which the test changes.
  use ExUnit.Case, async: false

  alias Lagrange.Product.Upgrade.Connection

  @defaults %{
    shipped: %{
      {:lagrange_kernel, :ash_domains} => [Lagrange.Accounts, Lagrange.Tenancy],
      {:lagrange_kernel, :held} => [enabled: true, limit: 3],
      {:lagrange_kernel, :held, :enabled} => true,
      {:lagrange_kernel, :held, :limit} => 3
    },
    suite: %{
      {:lagrange_kernel, :faked} => [store: Fake],
      {:lagrange_kernel, :faked, :store} => Fake
    }
  }

  @product """
  defmodule ProductApp.Product do
    use Lagrange.Product

    identity do
      name("Old name")
      currency(:usd)
      payments(ProductApp.Payments)
    end
  end
  """

  @application """
  defmodule ProductApp.Application do
    use Application

    def start(_type, _args) do
      Supervisor.start_link(children(), strategy: :one_for_one)
    end

    defp children do
      if Lagrange.Config.get_env(:product_app, :start_platform?, true) do
        :ok = Lagrange.Platform.Application.boot!()

        Lagrange.Platform.Application.children(
          ProductApp.Repo,
          Lagrange.Config.get_env(:product_app, :ash_domains, []),
          oban: oban()
        )
      else
        []
      end
    end

    def oban, do: Lagrange.Platform.Application.oban_config(ProductApp.Repo, queues: [a: 1])
  end
  """

  @hand_tree_helper """
  alias Lagrange.Platform.TestRepo

  migrations = LagrangeTestKit.migration_paths()

  LagrangeTestKit.start(
    migrations: migrations,
    objects: {:lagrange_storage, Lagrange.Storage.Objects},
    after: fn ->
      {:ok, _} = Supervisor.start_link([{Oban, repo: TestRepo}], strategy: :one_for_one)
    end,
    repos: [ProductApp.Repo, TestRepo],
    sandbox: :manual
  )
  """

  @mix """
  defmodule ProductApp.MixProject do
    use Mix.Project

    def project, do: [app: :product_app, version: "0.1.0", deps: []]
  end
  """

  @mix_listed """
  defmodule ProductApp.MixProject do
    use Mix.Project

    def project do
      [app: :product_app, version: "0.1.0", deps: [], aliases: [setup: ["deps.get"]]]
    end
  end
  """

  @moduletag :tmp_dir

  defp write(tmp, files) do
    defaults = %{
      "mix.exs" => @mix,
      "lib/product_app/product.ex" => @product,
      "config/config.exs" => """
      import Config

      config :product_app, ecto_repos: [ProductApp.Repo]
      config :lagrange_kernel, product: ProductApp.Product
      """,
      "config/test.exs" => "import Config\n"
    }

    for {path, content} <- Map.merge(defaults, files) do
      full = Path.join(tmp, path)
      File.mkdir_p!(Path.dirname(full))
      File.write!(full, content)
    end
  end

  defp upgrade(tmp, files) do
    write(tmp, files)

    File.cd!(tmp, fn ->
      igniter = Connection.migrate(Igniter.new(), @defaults)
      notices = igniter.notices
      assert igniter.issues == []
      Igniter.do_or_dry_run(igniter, yes: true)
      notices
    end)
  end

  defp read(tmp, path), do: File.read!(Path.join(tmp, path))

  @tag scenario: "platform/FR-079/S7"
  test "a key equal to the package's default goes, and a key with another value stays", %{
    tmp_dir: tmp
  } do
    upgrade(tmp, %{
      "config/config.exs" => """
      import Config

      config :product_app, ecto_repos: [ProductApp.Repo]
      config :lagrange_kernel, product: ProductApp.Product
      config :lagrange_kernel, ash_domains: [Lagrange.Tenancy, Lagrange.Accounts]
      config :lagrange_kernel, held: [enabled: true, limit: 9]
      config :lagrange_kernel, :other, 1

      if config_env() != :test do
        config :lagrange_kernel, held: [enabled: true, limit: 3]
      end
      """
    })

    config = read(tmp, "config/config.exs")
    refute config =~ "ash_domains"
    refute config =~ "enabled"
    refute config =~ "config_env"
    assert config =~ "limit: 9"
    assert config =~ "config :lagrange_kernel, :other, 1"
    assert config =~ "repo: ProductApp.Repo"
  end

  @tag scenario: "platform/FR-079/S7"
  @tag subject: "platform/FR-079/S7/suite-rows-leave-test-config-only"
  test "a value equal to a suite's fake goes from test config and nowhere else", %{tmp_dir: tmp} do
    upgrade(tmp, %{
      "config/config.exs" => """
      import Config

      config :product_app, ecto_repos: [ProductApp.Repo]
      config :lagrange_kernel, product: ProductApp.Product
      config :lagrange_kernel, faked: [store: Fake]
      """,
      "config/test.exs" => """
      import Config

      config :lagrange_kernel, faked: [store: Fake]
      config :product_app, start_platform?: false

      config :product_app, ProductApp.Repo,
        username: "old_role",
        ownership_timeout: :infinity
      """
    })

    assert read(tmp, "config/config.exs") =~ "faked"
    test = read(tmp, "config/test.exs")
    refute test =~ "faked"
    refute test =~ "start_platform?"
    refute test =~ "old_role"
    assert test =~ "ownership_timeout: :infinity"
  end

  @tag scenario: "platform/FR-102/S2"
  test "pipelines and a product name set as config move to the definition", %{tmp_dir: tmp} do
    upgrade(tmp, %{
      "config/config.exs" => """
      import Config

      config :product_app, ecto_repos: [ProductApp.Repo]
      config :lagrange_kernel, product: ProductApp.Product

      config :lagrange_engine, Lagrange.Engine,
        pipelines: ProductApp.Pipelines,
        event_sinks: [ProductApp.Sink],
        pubsub: ProductApp.PubSub

      config :lagrange_kernel, Lagrange.Tenancy.Lifecycle, participants: [ProductApp.Lifecycle]
      config :lagrange_kernel, Lagrange.Platform, product_name: "New name"
      """,
      "config/test.exs" => """
      import Config

      config :lagrange_engine, Lagrange.Engine, pipelines: ProductApp.TestPipelines
      """
    })

    config = read(tmp, "config/config.exs")

    for key <- ~w(pipelines event_sinks participants product_name) do
      refute config =~ key, key
    end

    assert config =~ "pubsub: ProductApp.PubSub"
    assert read(tmp, "config/test.exs") =~ "ProductApp.TestPipelines"

    product = read(tmp, "lib/product_app/product.ex")
    assert product =~ ~s|name("New name")|
    assert product =~ ~r/engine do\s+pipelines\(ProductApp.Pipelines\)/
    assert product =~ "event_sinks([ProductApp.Sink])"
    assert product =~ ~r/tenancy do\s+participants\(\[ProductApp.Lifecycle\]\)/
  end

  @tag scenario: "platform/FR-102/S2"
  @tag subject: "platform/FR-102/S2/payments-leave-identity"
  test "a provider named in identity moves to billing, so no fact holds two names", %{
    tmp_dir: tmp
  } do
    upgrade(tmp, %{})

    product = read(tmp, "lib/product_app/product.ex")
    identity = product |> String.split("end") |> hd()
    refute identity =~ "payments"
    assert product =~ ~r/billing do\s+payments\(ProductApp.Payments\)/
  end

  @tag scenario: "platform/FR-086/S2"
  @tag subject: "platform/FR-086/S2/upgrade-rewrites-the-application"
  test "an Application on the former calls supervises the one child", %{tmp_dir: tmp} do
    upgrade(tmp, %{"lib/product_app/application.ex" => @application})

    application = read(tmp, "lib/product_app/application.ex")
    refute application =~ "boot!"
    refute application =~ "start_platform?"
    refute application =~ "Application.children"
    assert application =~ "{Lagrange.Platform, product: ProductApp.Product, oban: oban()}"
    assert application =~ "Lagrange.Platform.oban_config(ProductApp.Repo, queues: [a: 1])"
  end

  @tag scenario: "platform/FR-086/S2"
  @tag subject: "platform/FR-086/S2/upgrader-names-the-replacement"
  test "a call the upgrade cannot rewrite is named with its replacement", %{tmp_dir: tmp} do
    notices =
      upgrade(tmp, %{
        "lib/product_app/application.ex" => """
        defmodule ProductApp.Application do
          alias Lagrange.Platform.Application, as: Boot

          def start(_type, _args), do: Boot.boot!()
        end
        """
      })

    assert Enum.any?(notices, fn notice ->
             notice =~ "lib/product_app/application.ex" and
               notice =~ "{Lagrange.Platform, product: ProductApp.Product}"
           end)
  end

  @tag scenario: "platform/FR-079/S2"
  @tag subject: "platform/FR-079/S2/helper-takes-the-one-entry"
  test "a helper starting the tree by hand calls start_platform, under the alias", %{tmp_dir: tmp} do
    upgrade(tmp, %{"test/test_helper.exs" => @hand_tree_helper})

    helper = read(tmp, "test/test_helper.exs")
    assert helper =~ "LagrangeTestKit.start_platform("
    assert helper =~ "product: ProductApp.Product"
    assert helper =~ "objects: {:lagrange_storage, Lagrange.Storage.Objects}"
    refute helper =~ "TestRepo"
    refute helper =~ "migrations"
    assert read(tmp, "mix.exs") =~ ~s|test: "test --no-start"|
    assert Lagrange.Product.Wiring.findings(tmp) == []
  end

  @tag scenario: "platform/FR-079/S2"
  @tag subject: "platform/FR-079/S2/helper-with-own-work-is-named"
  test "a helper starting more than the platform stays, and a notice names it", %{tmp_dir: tmp} do
    helper = """
    LagrangeTestKit.start(after: fn -> ProductApp.Seeds.run() end)
    """

    notices = upgrade(tmp, %{"test/test_helper.exs" => helper})

    assert read(tmp, "test/test_helper.exs") == helper
    assert Enum.any?(notices, &(&1 =~ "test/test_helper.exs" and &1 =~ "start_platform"))
  end

  @tag scenario: "platform/FR-079/S2"
  @tag subject: "platform/FR-079/S2/alias-joins-a-list"
  test "the alias joins a mix file's aliases", %{tmp_dir: tmp} do
    upgrade(tmp, %{
      "mix.exs" => @mix_listed,
      "test/test_helper.exs" => "LagrangeTestKit.start(sandbox: :manual)\n"
    })

    mix = read(tmp, "mix.exs")
    assert mix =~ ~s|setup: ["deps.get"]|
    assert mix =~ ~s|test: "test --no-start"|
  end

  @tag scenario: "platform/FR-079/S2"
  @tag subject: "platform/FR-079/S2/runtime-reads-the-table"
  test "runtime.exs reads the name table once", %{tmp_dir: tmp} do
    upgrade(tmp, %{
      "config/runtime.exs" => """
      import Config

      config :product_app, own: true
      """
    })

    first = read(tmp, "config/runtime.exs")
    assert first =~ "Lagrange.Product.Runtime.config(ProductApp.Product, config_env())"
    assert first =~ "config :product_app, own: true"

    File.cd!(tmp, fn ->
      Igniter.do_or_dry_run(Connection.migrate(Igniter.new(), @defaults), yes: true)
    end)

    assert read(tmp, "config/runtime.exs") == first
  end

  @tag scenario: "platform/FR-079/S2"
  @tag subject: "platform/FR-079/S2/role-statement"
  test "a repo on another role gets the statement that moves its tables", %{tmp_dir: tmp} do
    notices =
      upgrade(tmp, %{
        "config/dev.exs" => """
        import Config

        config :product_app, ProductApp.Repo, username: "former_app"
        """
      })

    assert Enum.any?(notices, &(&1 =~ "REASSIGN OWNED BY former_app TO product_app_app;"))
  end
end
