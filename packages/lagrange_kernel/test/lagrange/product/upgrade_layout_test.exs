defmodule Lagrange.Product.UpgradeLayoutTest do
  @moduledoc "What the upgrade to the one connection does to a product's sources."
  # Sync: node_cwd -- the upgrade reads the product from the working directory, which the test changes.
  use ExUnit.Case, async: false

  alias Lagrange.Product.Upgrade.Connection
  alias Lagrange.Product.Upgrade.Defaults

  @defaults %{
    shipped: %{
      {:lagrange_kernel, :ash_domains} => [Lagrange.Accounts, Lagrange.Tenancy],
      {:lagrange_kernel, :held} => [enabled: true, limit: 3],
      {:lagrange_kernel, :switch} => :on
    },
    code: %{
      {:lagrange_kernel, :reach} => :near,
      {:lagrange_kernel, :read, :limit} => 7
    },
    suite: %{
      {:lagrange_kernel, :faked} => [store: Fake]
    }
  }

  @kit_helper "LagrangeTestKit.start_platform(product: ProductApp.Product)\n"

  @mix_function """
  defmodule ProductApp.MixProject do
    use Mix.Project

    def project do
      [app: :product_app, version: "0.1.0", deps: [], aliases: [test: [&suite/1]]]
    end

    defp suite(args), do: Mix.Task.run("my.container", ["--no-start" | args])
  end
  """

  @product """
  defmodule ProductApp.Product do
    use Lagrange.Product

    identity do
      name("Old name")
      currency(:usd)
    end

    billing do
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

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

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

  # The upgrade stops: it answers the places left unfinished and writes none of the files.
  defp refused(tmp, files) do
    write(tmp, files)
    before = tree(tmp)

    issues =
      File.cd!(tmp, fn ->
        igniter = Connection.migrate(Igniter.new(), @defaults)
        assert igniter.issues != []
        assert Igniter.do_or_dry_run(igniter, yes: true) == :issues
        igniter.issues
      end)

    assert tree(tmp) == before
    issues
  end

  defp tree(tmp) do
    for path <- Path.wildcard(Path.join(tmp, "**/*")), File.regular?(path), into: %{} do
      {Path.relative_to(path, tmp), File.read!(path)}
    end
  end

  defp read(tmp, path), do: File.read!(Path.join(tmp, path))

  defp one_line(text), do: String.replace(text, ~r/\s*\n\s*/, " ")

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
      config :lagrange_kernel, switch: :on
      config :lagrange_kernel, reach: :near
      config :lagrange_kernel, read: [limit: 7, mode: :own]
      config :lagrange_kernel, :other, 1

      if config_env() != :test do
        config :lagrange_kernel, :extra, 1
        config :lagrange_kernel, switch: :on
      end
      """
    })

    config = read(tmp, "config/config.exs")
    refute config =~ "ash_domains"
    refute config =~ "switch"
    refute config =~ "reach"
    refute config =~ "limit: 7"
    assert config =~ "read: [mode: :own]"
    assert config =~ "config :lagrange_kernel, :other, 1"
    assert config =~ "config :lagrange_kernel, :extra, 1"
    assert config =~ "repo: ProductApp.Repo"
  end

  @tag scenario: "platform/FR-079/S7"
  @tag subject: "platform/FR-079/S7/option-of-a-shipped-key-stays"
  test "an option equal to a shipped key's stays, since a row replaces that key whole", %{
    tmp_dir: tmp
  } do
    upgrade(tmp, %{
      "config/config.exs" => """
      import Config

      config :product_app, ecto_repos: [ProductApp.Repo]
      config :lagrange_kernel, product: ProductApp.Product
      config :lagrange_kernel, held: [enabled: true, limit: 9]
      """
    })

    assert read(tmp, "config/config.exs") =~ "held: [enabled: true, limit: 9]"
  end

  @tag scenario: "platform/FR-079/S7"
  @tag subject: "platform/FR-079/S7/an-env-row-is-read-over-the-base"
  test "a row restoring a default over another value stays, since the merged answer needs it", %{
    tmp_dir: tmp
  } do
    upgrade(tmp, %{
      "config/config.exs" => """
      import Config

      config :product_app, ecto_repos: [ProductApp.Repo]
      config :lagrange_kernel, product: ProductApp.Product
      config :lagrange_kernel, switch: :off
      config :lagrange_kernel, reach: :far
      import_config "\#{config_env()}.exs"
      """,
      "config/test.exs" => """
      import Config

      config :lagrange_kernel, switch: :on
      config :lagrange_kernel, reach: :near
      """,
      "config/dev.exs" => "import Config\n"
    })

    test = read(tmp, "config/test.exs")
    assert test =~ "switch: :on"
    assert test =~ "reach: :near"
    assert read(tmp, "config/config.exs") =~ "switch: :off"
  end

  @tag scenario: "platform/FR-079/S7"
  @tag subject: "platform/FR-079/S7/a-base-row-goes-when-no-env-needs-it"
  test "a default set in every file goes from each of them", %{tmp_dir: tmp} do
    upgrade(tmp, %{
      "config/config.exs" => """
      import Config

      config :product_app, ecto_repos: [ProductApp.Repo]
      config :lagrange_kernel, product: ProductApp.Product
      config :lagrange_kernel, switch: :on
      """,
      "config/test.exs" => """
      import Config

      config :lagrange_kernel, switch: :on
      """
    })

    refute read(tmp, "config/config.exs") =~ "switch"
    refute read(tmp, "config/test.exs") =~ "switch"
  end

  @tag scenario: "platform/FR-079/S7"
  @tag subject: "platform/FR-079/S7/an-unread-condition-keeps-its-key"
  test "a row under a condition the upgrade cannot read keeps its key in every file", %{
    tmp_dir: tmp
  } do
    upgrade(tmp, %{
      "config/config.exs" => """
      import Config

      config :product_app, ecto_repos: [ProductApp.Repo]
      config :lagrange_kernel, product: ProductApp.Product
      config :lagrange_kernel, switch: :on

      if System.get_env("OWN") do
        config :lagrange_kernel, switch: :off
      end
      """
    })

    config = read(tmp, "config/config.exs")
    assert config =~ "switch: :on"
    assert config =~ "switch: :off"
  end

  @tag scenario: "platform/FR-079/S7"
  @tag subject: "platform/FR-079/S7/an-unread-condition-in-another-env-is-no-matter"
  test "a condition read only in prod leaves test's default free to go", %{tmp_dir: tmp} do
    upgrade(tmp, %{
      "config/test.exs" => """
      import Config

      config :lagrange_kernel, switch: :on
      """,
      "config/runtime.exs" => """
      import Config

      if config_env() == :prod do
        if System.get_env("OWN") do
          config :lagrange_kernel, switch: :off
        end
      end
      """
    })

    refute read(tmp, "config/test.exs") =~ "switch"
    assert read(tmp, "config/runtime.exs") =~ "switch: :off"
  end

  @tag scenario: "platform/FR-079/S7"
  @tag subject: "platform/FR-079/S7/suite-rows-leave-test-config-only"
  test "a value equal to a suite's fake goes from test config and nowhere else", %{tmp_dir: tmp} do
    notices =
      upgrade(tmp, %{
        "test/test_helper.exs" => @kit_helper,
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
          password: "app",
          hostname: "localhost",
          pool_size: {Lagrange.TestKit.PoolSize, :size, []},
          ownership_timeout: :infinity
        """
      })

    assert read(tmp, "config/config.exs") =~ "faked"
    test = read(tmp, "config/test.exs")
    refute test =~ "start_platform?"
    refute test =~ "password"
    refute test =~ "hostname"
    refute test =~ "pool_size"
    assert test =~ "username: \"old_role\""
    assert test =~ "ownership_timeout: :infinity"
    assert Enum.any?(notices, &(&1 =~ "config/test.exs:" and &1 =~ "old_role"))
  end

  @tag scenario: "platform/FR-079/S7"
  @tag subject: "platform/FR-079/S7/credentials-other-than-the-table-stay"
  test "test credentials other than the name table's stay", %{tmp_dir: tmp} do
    upgrade(tmp, %{
      "test/test_helper.exs" => @kit_helper,
      "config/test.exs" => """
      import Config

      config :product_app, ProductApp.Repo,
        password: "own",
        hostname: "db.internal",
        port: 5433,
        database: "product_app_custom_test",
        pool_size: 10
      """
    })

    test = read(tmp, "config/test.exs")

    for row <- [
          ~s|"own"|,
          ~s|"db.internal"|,
          "5433",
          ~s|"product_app_custom_test"|,
          "pool_size: 10"
        ] do
      assert test =~ row, row
    end
  end

  @tag scenario: "platform/FR-079/S7"
  @tag subject: "platform/FR-079/S7/credentials-read-by-env-match-the-table"
  test "a row reading the suite's variables with the table's defaults goes", %{tmp_dir: tmp} do
    upgrade(tmp, %{
      "test/test_helper.exs" => @kit_helper,
      "config/test.exs" => """
      import Config

      config :product_app, ProductApp.Repo,
        password: System.get_env("LAGRANGE_TEST_DB_PASSWORD", "app"),
        hostname: System.get_env("LAGRANGE_TEST_DB_HOST") || System.get_env("LAGRANGE_DB_HOST", "localhost"),
        port: String.to_integer(System.get_env("LAGRANGE_TEST_DB_PORT") || "5432"),
        ownership_timeout: :infinity
      """
    })

    test = read(tmp, "config/test.exs")
    refute test =~ "LAGRANGE_TEST_DB"
    assert test =~ "ownership_timeout: :infinity"
  end

  @tag scenario: "platform/FR-079/S7"
  @tag subject: "platform/FR-079/S7/suite-off-the-kit-keeps-its-rows"
  test "a suite off the kit keeps its connection and its suite rows", %{tmp_dir: tmp} do
    upgrade(tmp, %{
      "config/test.exs" => """
      import Config

      config :lagrange_kernel, faked: [store: Fake]
      config :product_app, ProductApp.Repo, password: "app", pool_size: 10
      """
    })

    test = read(tmp, "config/test.exs")
    assert test =~ "faked"
    assert test =~ ~s|password: "app"|
    assert test =~ "pool_size: 10"
  end

  @tag scenario: "platform/FR-079/S7"
  @tag subject: "platform/FR-079/S7/former-repo-row-moves-to-the-kernel"
  test "the former repo row moves to the kernel's when ecto_repos cannot be read", %{tmp_dir: tmp} do
    upgrade(tmp, %{
      "config/config.exs" => """
      import Config

      config :product_app, ecto_repos: Enum.map(~w(Repo), &Module.concat(ProductApp, &1))
      config :lagrange_kernel, product: ProductApp.Product
      config :lagrange_resource, repo: ProductApp.Repo
      """
    })

    config = read(tmp, "config/config.exs")
    refute config =~ "lagrange_resource"
    assert config =~ "repo: ProductApp.Repo"
  end

  @tag scenario: "platform/FR-079/S7"
  @tag subject: "platform/FR-079/S7/former-repo-row-needs-a-repo"
  test "the former repo row stays and fails the upgrade when no repo can be named", %{
    tmp_dir: tmp
  } do
    issues =
      refused(tmp, %{
        "config/config.exs" => """
        import Config

        config :lagrange_kernel, product: ProductApp.Product
        config :lagrange_resource, repo: Module.concat(ProductApp, Repo)
        """
      })

    assert Enum.any?(issues, &(&1 =~ "config/config.exs:4"))
  end

  @tag scenario: "platform/FR-079/S7"
  @tag subject: "platform/FR-079/S7/unread-repos-fail"
  test "a repo list the upgrade cannot read fails it when nothing else names the repo", %{
    tmp_dir: tmp
  } do
    issues =
      refused(tmp, %{
        "config/config.exs" => """
        import Config

        config :product_app, ecto_repos: Enum.map(~w(Repo), &Module.concat(ProductApp, &1))
        config :lagrange_kernel, product: ProductApp.Product
        """
      })

    assert Enum.any?(issues, &(&1 =~ "config/config.exs:3"))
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

  @tag scenario: "platform/FR-086/S2"
  @tag subject: "platform/FR-086/S2/upgrade-rewrites-the-application"
  test "an Application on the former calls supervises the one child", %{tmp_dir: tmp} do
    upgrade(tmp, %{"lib/product_app/application.ex" => @application})

    application = read(tmp, "lib/product_app/application.ex")
    refute application =~ "boot!"
    refute application =~ "start_platform?"
    refute application =~ "Application.children"

    assert one_line(application) =~
             "{Lagrange.Platform, product: ProductApp.Product, " <>
               "domains: Lagrange.Config.get_env(:product_app, :ash_domains, []), oban: oban()}"

    assert application =~ "Lagrange.Platform.oban_config(ProductApp.Repo, queues: [a: 1])"
  end

  @tag scenario: "platform/FR-086/S2"
  @tag subject: "platform/FR-086/S2/upgrader-names-the-replacement"
  test "a call the upgrade cannot rewrite fails it, naming the line and the replacement", %{
    tmp_dir: tmp
  } do
    issues =
      refused(tmp, %{
        "lib/product_app/application.ex" => """
        defmodule ProductApp.Application do
          alias Lagrange.Platform.Application, as: Boot

          def start(_type, _args), do: Boot.boot!()
        end
        """
      })

    assert Enum.any?(issues, fn issue ->
             issue =~ "lib/product_app/application.ex:4" and
               issue =~ "{Lagrange.Platform, product: ProductApp.Product}"
           end)
  end

  @tag scenario: "platform/FR-086/S2"
  @tag subject: "platform/FR-086/S2/own-boot-function-is-not-the-former-one"
  test "a product's own function named like a former call stays", %{tmp_dir: tmp} do
    own = """
    defmodule ProductApp.Boot do
      def boot!, do: :ok
      def run, do: ProductApp.Boot.boot!()
      def text, do: "Application.boot! was the former call"
    end
    """

    upgrade(tmp, %{"lib/product_app/boot.ex" => own})

    assert read(tmp, "lib/product_app/boot.ex") == own
  end

  @tag scenario: "platform/FR-086/S2"
  @tag subject: "platform/FR-086/S2/switch-outside-a-test-fails"
  test "turning the former switch on in lib fails the upgrade with its line", %{tmp_dir: tmp} do
    issues =
      refused(tmp, %{
        "lib/product_app/switch.ex" => """
        defmodule ProductApp.Switch do
          def on, do: Application.put_env(:product_app, :start_platform?, true)
        end
        """
      })

    assert Enum.any?(issues, &(&1 =~ "lib/product_app/switch.ex:2"))
  end

  @tag scenario: "platform/FR-086/S2"
  @tag subject: "platform/FR-086/S2/nested-options-stay-parsable"
  test "nested options on the former children call stay on the one child", %{tmp_dir: tmp} do
    upgrade(tmp, %{
      "lib/product_app/application.ex" => """
      defmodule ProductApp.Application do
        def children do
          Lagrange.Platform.Application.children(
            ProductApp.Repo,
            Application.get_env(:product_app, :ash_domains, []),
            oban: [queues: [a: 1]]
          )
        end
      end
      """
    })

    application = read(tmp, "lib/product_app/application.ex")

    assert one_line(application) =~
             "{Lagrange.Platform, product: ProductApp.Product, " <>
               "domains: Application.get_env(:product_app, :ash_domains, []), " <>
               "oban: [queues: [a: 1]]}"

    assert {:ok, _} = Code.string_to_quoted(application)
  end

  @tag scenario: "platform/FR-086/S2"
  @tag subject: "platform/FR-086/S2/foreign-domains-fail"
  test "a children call on domains of its own stays and fails the upgrade", %{tmp_dir: tmp} do
    issues =
      refused(tmp, %{
        "lib/product_app/application.ex" => """
        defmodule ProductApp.Application do
          def children do
            Lagrange.Platform.Application.children(ProductApp.Repo, [ProductApp.Own])
          end
        end
        """
      })

    assert Enum.any?(issues, &(&1 =~ "lib/product_app/application.ex:3"))
  end

  @tag scenario: "platform/FR-086/S2"
  @tag subject: "platform/FR-086/S2/gate-with-work-of-its-own-fails"
  test "a gate with an else of its own, or the other way round, fails the upgrade", %{
    tmp_dir: tmp
  } do
    with_else =
      refused(tmp, %{
        "lib/product_app/application.ex" => """
        defmodule ProductApp.Application do
          def children do
            if Application.get_env(:product_app, :start_platform?, true) do
              [ProductApp.Worker]
            else
              [ProductApp.Fallback]
            end
          end
        end
        """
      })

    assert Enum.any?(with_else, &(&1 =~ "lib/product_app/application.ex:3"))

    inverted =
      refused(tmp, %{
        "lib/product_app/application.ex" => """
        defmodule ProductApp.Application do
          def children do
            if !Application.get_env(:product_app, :start_platform?, true) do
              [ProductApp.Worker]
            end
          end
        end
        """
      })

    assert Enum.any?(inverted, &(&1 =~ "lib/product_app/application.ex:3"))
  end

  @tag scenario: "platform/FR-086/S2"
  @tag subject: "platform/FR-086/S2/single-expression-boot-fails"
  test "a boot call that is the function's answer stays and fails the upgrade", %{tmp_dir: tmp} do
    issues =
      refused(tmp, %{
        "lib/product_app/application.ex" => """
        defmodule ProductApp.Application do
          def check do
            Lagrange.Platform.Application.boot!()
          end
        end
        """
      })

    assert Enum.any?(issues, &(&1 =~ "lib/product_app/application.ex:3"))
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
    refute helper =~ "repos:"
    refute helper =~ "alias"
    refute helper =~ "migrations"
    assert read(tmp, "mix.exs") =~ ~s|test: "test --no-start"|
    assert Lagrange.Product.Wiring.findings(tmp) == []
  end

  @tag scenario: "platform/FR-079/S2"
  @tag subject: "platform/FR-079/S2/helper-with-own-work-is-named"
  test "a helper starting more than the platform fails the upgrade with its line", %{tmp_dir: tmp} do
    issues =
      refused(tmp, %{
        "test/test_helper.exs" => """
        ExUnit.configure(max_cases: 1)
        LagrangeTestKit.start(after: fn -> ProductApp.Seeds.run() end)
        """
      })

    assert Enum.any?(issues, &(&1 =~ "test/test_helper.exs:2" and &1 =~ "start_platform"))
  end

  for {name, body} <- [
        {"a call of its own", "ProductApp.Seeds.run()"},
        {"a local closure", "seed.()"},
        {"a number", "{:ok, _} = Supervisor.start_link([], name: 7)"},
        {"a captured module of its own",
         "Supervisor.start_link([ProductApp.Worker], strategy: :one_for_one)"}
      ] do
    @tag scenario: "platform/FR-079/S2"
    @tag subject: "platform/FR-079/S2/after-with-own-work-fails"
    @tag body: body
    test "an after: holding #{name} fails the upgrade with its line", %{tmp_dir: tmp, body: body} do
      issues =
        refused(tmp, %{
          "test/test_helper.exs" => """
          seed = fn -> :ok end

          LagrangeTestKit.start(
            after: fn -> #{body} end
          )
          """
        })

      assert Enum.any?(issues, &(&1 =~ "test/test_helper.exs:4"))
    end
  end

  @tag scenario: "platform/FR-079/S2"
  @tag subject: "platform/FR-079/S2/unread-options-fail"
  test "a start call on options the upgrade cannot read fails it with its line", %{tmp_dir: tmp} do
    issues =
      refused(tmp, %{
        "test/test_helper.exs" => """
        opts = [sandbox: :manual]
        LagrangeTestKit.start(opts)
        """
      })

    assert Enum.any?(issues, &(&1 =~ "test/test_helper.exs:2"))
  end

  @tag scenario: "platform/FR-079/S2"
  @tag subject: "platform/FR-079/S2/custom-build-fails"
  test "a helper building its template database its own way fails the upgrade", %{tmp_dir: tmp} do
    issues =
      refused(tmp, %{
        "test/test_helper.exs" => """
        LagrangeTestKit.start(
          build: {"/own", ["make"], []}
        )
        """
      })

    assert Enum.any?(issues, &(&1 =~ "test/test_helper.exs:2"))
  end

  @tag scenario: "platform/FR-079/S2"
  @tag subject: "platform/FR-079/S2/statements-stay-in-place"
  test "statements and options no proof covers stay where they were", %{tmp_dir: tmp} do
    upgrade(tmp, %{
      "test/test_helper.exs" => """
      alias ProductApp.Own
      alias Lagrange.Platform.TestRepo

      own = Own.path()
      Mox.defmock(Own.Mock, for: Own)

      LagrangeTestKit.start(
        migrations: [own],
        template: [own],
        sandbox: :auto,
        storage: {Own, :store},
        repos: [ProductApp.Repo, TestRepo, Own.Repo],
        after: fn -> {:ok, _} = Supervisor.start_link([{Oban, repo: TestRepo}], strategy: :one_for_one) end
      )

      Mox.stub_with(Own.Mock, Own)
      """
    })

    helper = read(tmp, "test/test_helper.exs")
    assert helper =~ "alias ProductApp.Own"
    assert helper =~ "migrations: [own]"
    assert helper =~ "template: [own]"
    assert helper =~ "sandbox: :auto"
    assert helper =~ "storage: {Own, :store}"
    assert helper =~ "Own.Repo"
    refute helper =~ "after:"

    positions =
      for text <- ["own = Own.path()", "Mox.defmock", "start_platform(", "Mox.stub_with"] do
        {index, _} = :binary.match(helper, text)
        index
      end

    assert positions == Enum.sort(positions)
  end

  @tag scenario: "platform/FR-079/S2"
  @tag subject: "platform/FR-079/S2/alias-only-for-a-rewritten-helper"
  test "a helper on plain ExUnit gets no alias, so its app still starts", %{tmp_dir: tmp} do
    upgrade(tmp, %{"test/test_helper.exs" => "ExUnit.start()\n"})

    assert read(tmp, "test/test_helper.exs") == "ExUnit.start()\n"
    refute read(tmp, "mix.exs") =~ "--no-start"
    assert Lagrange.Product.Wiring.findings(tmp) == []
  end

  @tag scenario: "platform/FR-079/S2"
  @tag subject: "platform/FR-079/S2/alias-unwritable-fails"
  test "a mix file holding its aliases out of reach fails the upgrade with its line", %{
    tmp_dir: tmp
  } do
    issues =
      refused(tmp, %{
        "mix.exs" => """
        defmodule ProductApp.MixProject do
          use Mix.Project

          def project do
            [app: :product_app, version: "0.1.0", deps: [], aliases: Own.aliases()]
          end
        end
        """,
        "test/test_helper.exs" => "LagrangeTestKit.start(sandbox: :manual)\n"
      })

    assert Enum.any?(issues, &(&1 =~ ~r/mix\.exs:\d+/ and &1 =~ "--no-start"))
  end

  @tag scenario: "platform/FR-079/S2"
  @tag subject: "platform/FR-079/S2/function-alias-stays"
  test "a function alias passing --no-start is left as it is", %{tmp_dir: tmp} do
    upgrade(tmp, %{
      "mix.exs" => @mix_function,
      "test/test_helper.exs" => "LagrangeTestKit.start(sandbox: :manual)\n"
    })

    assert read(tmp, "mix.exs") == @mix_function
    assert Lagrange.Product.Wiring.findings(tmp) == []
  end

  @tag scenario: "platform/FR-079/S2"
  @tag subject: "platform/FR-079/S2/function-alias-that-starts-fails"
  test "a function alias that does not pass --no-start fails the upgrade with its line", %{
    tmp_dir: tmp
  } do
    issues =
      refused(tmp, %{
        "mix.exs" => String.replace(@mix_function, ~s("--no-start" | args), "args"),
        "test/test_helper.exs" => "LagrangeTestKit.start(sandbox: :manual)\n"
      })

    assert Enum.any?(issues, &(&1 =~ ~r/mix\.exs:\d+/ and &1 =~ "--no-start"))
  end

  @tag scenario: "platform/FR-102/S2"
  @tag subject: "platform/FR-102/S2/one-name-for-the-provider"
  test "identity takes no provider, so the upgrade leaves one there for the compiler to reject",
       %{tmp_dir: tmp} do
    source = """
    defmodule ProductApp.ProviderInIdentity do
      use Lagrange.Product

      identity do
        name("Named")
        currency(:usd)
        payments(ProductApp.Payments)
      end
    end
    """

    assert_raise CompileError, fn -> Code.compile_string(source) end

    upgrade(tmp, %{"lib/product_app/product.ex" => source})

    product = read(tmp, "lib/product_app/product.ex")
    assert product |> String.split("end") |> hd() =~ "payments(ProductApp.Payments)"
    refute product =~ "billing do"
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
  @tag subject: "platform/FR-079/S2/runtime-on-any-text"
  test "runtime.exs takes the call beneath its import whatever else it holds", %{tmp_dir: tmp} do
    upgrade(tmp, %{
      "config/runtime.exs" => """
      # Our runtime settings.
      import Config

      if config_env() == :prod do
        config :product_app, own: true
      end
      """
    })

    runtime = read(tmp, "config/runtime.exs")
    assert runtime =~ "Lagrange.Product.Runtime.config(ProductApp.Product, config_env())"
    assert runtime =~ "# Our runtime settings."
    assert runtime =~ "config :product_app, own: true"
  end

  @tag scenario: "platform/FR-079/S2"
  @tag subject: "platform/FR-079/S2/runtime-without-import-fails"
  test "runtime.exs with no import of Config fails the upgrade", %{tmp_dir: tmp} do
    issues =
      refused(tmp, %{"config/runtime.exs" => "Application.put_env(:product_app, :own, true)\n"})

    assert Enum.any?(issues, &(&1 =~ "config/runtime.exs:1"))
  end

  @tag scenario: "platform/FR-102/S2"
  @tag subject: "platform/FR-102/S2/facts-differing-between-envs-fail"
  test "a fact differing between dev and prod stays and fails the upgrade", %{tmp_dir: tmp} do
    issues =
      refused(tmp, %{
        "config/dev.exs" => """
        import Config

        config :lagrange_engine, Lagrange.Engine, pipelines: ProductApp.DevPipelines
        """,
        "config/prod.exs" => """
        import Config

        config :lagrange_engine, Lagrange.Engine, pipelines: ProductApp.ProdPipelines
        """
      })

    assert Enum.any?(issues, &(&1 =~ "config/dev.exs:3" and &1 =~ "config/prod.exs:3"))
  end

  @tag scenario: "platform/FR-102/S2"
  @tag subject: "platform/FR-102/S2/fact-stated-the-same-moves"
  test "a fact stated alike in dev and prod moves, and leaves both files", %{tmp_dir: tmp} do
    upgrade(tmp, %{
      "config/dev.exs" => """
      import Config

      config :lagrange_engine, Lagrange.Engine, pipelines: ProductApp.Pipelines
      """,
      "config/prod.exs" => """
      import Config

      config :lagrange_engine, Lagrange.Engine, pipelines: ProductApp.Pipelines
      """
    })

    refute read(tmp, "config/dev.exs") =~ "pipelines"
    refute read(tmp, "config/prod.exs") =~ "pipelines"
    assert read(tmp, "lib/product_app/product.ex") =~ "pipelines(ProductApp.Pipelines)"
  end

  @tag scenario: "platform/FR-079/S2"
  @tag subject: "platform/FR-079/S2/several-products"
  test "several products fail the upgrade unless config names the one", %{tmp_dir: tmp} do
    other = """
    defmodule ProductApp.Other do
      use Lagrange.Product

      identity do
        name("Other")
        currency(:usd)
      end
    end
    """

    unnamed =
      refused(tmp, %{
        "lib/product_app/other.ex" => other,
        "config/config.exs" => """
        import Config

        config :product_app, ecto_repos: [ProductApp.Repo]
        """
      })

    assert Enum.any?(
             unnamed,
             &(&1 =~ "lib/product_app/other.ex:" and &1 =~ "lib/product_app/product.ex:")
           )

    upgrade(tmp, %{
      "config/config.exs" => """
      import Config

      config :product_app, ecto_repos: [ProductApp.Repo]
      config :lagrange_kernel, product: ProductApp.Other
      """,
      "test/test_helper.exs" => "LagrangeTestKit.start(sandbox: :manual)\n"
    })

    assert read(tmp, "test/test_helper.exs") =~ "product: ProductApp.Other"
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
    assert Enum.any?(notices, &(&1 =~ "config/dev.exs:3"))
  end

  @tag scenario: "platform/FR-079/S2"
  @tag subject: "platform/FR-079/S2/second-run-changes-nothing"
  test "a second upgrade changes nothing", %{tmp_dir: tmp} do
    upgrade(tmp, %{
      "lib/product_app/application.ex" => @application,
      "test/test_helper.exs" => @hand_tree_helper,
      "config/config.exs" => """
      import Config

      config :product_app, ecto_repos: [ProductApp.Repo]
      config :lagrange_kernel, product: ProductApp.Product
      config :lagrange_kernel, switch: :on
      config :lagrange_engine, Lagrange.Engine, pipelines: ProductApp.Pipelines
      """,
      "config/test.exs" => """
      import Config

      config :product_app, start_platform?: false
      config :lagrange_kernel, faked: [store: Fake]
      config :product_app, ProductApp.Repo, password: "app", ownership_timeout: :infinity
      """,
      "config/runtime.exs" => """
      import Config

      config :product_app, own: true
      """
    })

    first = tree(tmp)

    File.cd!(tmp, fn ->
      igniter = Connection.migrate(Igniter.new(), @defaults)
      assert igniter.issues == []
      Igniter.do_or_dry_run(igniter, yes: true)
    end)

    assert tree(tmp) == first
  end

  @tag scenario: "platform/FR-079/S2"
  @tag subject: "platform/FR-079/S2/code-defaults-are-read"
  test "the defaults table sees a default that moved into code" do
    defaults =
      Defaults.read_defaults("""
      defmodule Lagrange.Sample do
        alias Lagrange.Config

        @limit Application.compile_env(:lagrange_sample, [__MODULE__, :limit], 3)

        def own, do: Config.get_env(:lagrange_sample, :own, :yes)
        def size, do: Config.get_env(:lagrange_sample, __MODULE__, [])[:size] || 10
        def mode, do: Keyword.get(config(), :mode, :fast)
        def conflicted_a, do: Config.get_env(:lagrange_sample, :conflicted, 1)
        def conflicted_b, do: Config.get_env(:lagrange_sample, :conflicted, 2)
        def required, do: Application.fetch_env!(:lagrange_sample, :required)

        defp config, do: Application.get_env(:lagrange_sample, __MODULE__, [])
      end
      """)

    assert defaults[{:lagrange_sample, :own}] == :yes
    assert defaults[{:lagrange_sample, Lagrange.Sample, :size}] == 10
    assert defaults[{:lagrange_sample, Lagrange.Sample, :mode}] == :fast
    assert defaults[{:lagrange_sample, Lagrange.Sample, :limit}] == 3
    refute Map.has_key?(defaults, {:lagrange_sample, :conflicted})
    refute Map.has_key?(defaults, {:lagrange_sample, :required})
  end

  @tag scenario: "platform/FR-079/S2"
  @tag subject: "platform/FR-079/S2/installed-table-holds-three-sources"
  test "the installed table holds .app env, code defaults and suite rows" do
    defaults = Defaults.installed()

    assert %{shipped: %{}, code: code, suite: %{}} = defaults
    assert map_size(code) > 0
    assert Enum.all?(Map.keys(defaults.shipped), &match?({_app, _key}, &1))
  end
end
