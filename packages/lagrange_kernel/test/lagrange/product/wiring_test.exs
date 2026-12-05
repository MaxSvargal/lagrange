defmodule Lagrange.Product.WiringTest do
  @moduledoc "A product knows the framework checkout only to resolve its dependencies (`platform/FR-079`)."
  # Sync: node_cwd -- the upgrade reads the product from the working directory, which the test changes
  use ExUnit.Case, async: false

  alias Lagrange.Product.Upgrade.Layout
  alias Lagrange.Product.Wiring

  defmodule Departing do
    @moduledoc false
    use Lagrange.Product

    departures do
      departure(:contexts, "Kept")
    end
  end

  @checkout Path.expand("../../../../..", __DIR__)

  @lagrange ~S[System.get_env("LAGRANGE_PATH") || Path.join(__DIR__, "deps/lagrange")]

  @root_mix """
  defmodule Product.MixProject do
    use Mix.Project

    @lagrange "lagrange.exs" |> Path.expand(__DIR__) |> Code.eval_file() |> elem(0)

    def project, do: [apps_path: "apps", deps: deps()]

    defp deps do
      [{:gatehouse, path: lagrange("gatehouse"), only: [:dev, :test], runtime: false}]
    end

    defp lagrange(package), do: Path.join([@lagrange, "packages", package])
  end
  """

  @app_mix """
  defmodule ProductApp.MixProject do
    use Mix.Project

    @lagrange elem(Code.eval_file("../../lagrange.exs", __DIR__), 0)

    def project, do: [app: :product_app, deps: deps(), aliases: [test: "test --no-start"]]

    defp deps do
      [
        {:lagrange_kernel, path: lagrange("lagrange_kernel")},
        {:lagrange_engine, path: lagrange("lagrange_engine")}
      ]
    end

    defp lagrange(package), do: Path.join([@lagrange, "packages", package])
  end
  """

  @config """
  import Config

  config :product_app, ecto_repos: [ProductApp.Repo]

  lagrange = elem(Code.eval_file("../lagrange.exs", __DIR__), 0)

  # Absent only until the first `mix deps.get` fetches Lagrange.
  framework_configs =
    for file <-
          if(config_env() == :test,
            do: ~w(lagrange_engine/config/config.exs lagrange_engine/config/test_with_platform.exs),
            else:
              ~w(lagrange_kernel/config/config.exs lagrange_billing/config/billing.exs
                 lagrange_storage/config/storage.exs lagrange_engine/config/config.exs)
          ),
        path = Path.join(lagrange, "packages/\#{file}"),
        File.exists?(path),
        do: path

  for path <- framework_configs, do: import_config(path)

  config :lagrange_kernel, repo: ProductApp.Repo

  import_config "\#{config_env()}.exs"
  """

  @test_helper """
  lagrange = "../../../lagrange.exs" |> Path.expand(__DIR__) |> Code.eval_file() |> elem(0)

  migrations =
    Enum.map(
      ~w(packages/lagrange_kernel/priv/repo packages/lagrange_kernel/dev/standalone)
      |> Enum.map(&Path.join(lagrange, &1))
      |> Kernel.++([Path.expand("../priv/repo", __DIR__)]),
      &Path.join(&1, "migrations")
    )

  LagrangeTestKit.start(migrations: migrations)
  """

  @gatehouse """
  [
    tests: [globals: ["mix.lock", "lagrange.exs", "config/**"]],
    openspec: [upstream: ["lagrange.exs" |> Code.eval_file() |> elem(0)]]
  ]
  """

  @promoted """
  defmodule ProductApp.TemplateTest do
    use ExUnit.Case

    @root Path.expand("../../../..", __DIR__)
    @packages @root |> Path.join("lagrange.exs") |> Code.eval_file() |> elem(0) |> Path.join("packages")

    def copied, do: for(file <- ~w(.gatehouse.exs lagrange.exs), do: Path.join(@root, file))
  end
  """

  @release """
  defmodule ProductApp.Release do
    @root Path.expand("../../../..", __DIR__)

    def framework, do: Path.expand(elem(Code.eval_file("lagrange.exs", @root), 0))
    def copied, do: [".gatehouse.exs", "lagrange.exs"]
  end
  """

  @definition """
  defmodule ProductApp.Product do
    use Lagrange.Product
  end
  """

  setup do
    tmp = outside_tmp("wiring")
    File.mkdir_p!(Path.join(tmp, "deps"))
    File.ln_s!(@checkout, Path.join(tmp, "deps/lagrange"))

    write(tmp, %{
      "lagrange.exs" => @lagrange,
      "mix.exs" => @root_mix,
      ".gatehouse.exs" => @gatehouse,
      "config/config.exs" => @config,
      "config/dev.exs" => "import Config\n",
      "config/test.exs" => "import Config\n",
      "config/prod.exs" => "import Config\n",
      "apps/product_app/mix.exs" => @app_mix,
      "apps/product_app/test/test_helper.exs" => @test_helper,
      "apps/product_app/test/promoted/template_test.exs" => @promoted,
      "apps/product_app/lib/product_app/release.ex" => @release
    })

    %{product: tmp, tmp_dir: tmp}
  end

  defp outside_tmp(prefix) do
    dir = Path.join(System.tmp_dir!(), "#{prefix}-#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)
    on_exit(fn -> File.rm_rf(dir) end)
    {real, 0} = System.cmd("realpath", [dir])
    String.trim(real)
  end

  @tag scenario: "platform/FR-079/S1"
  test "a fresh starter knows no checkout and resolves its packages through lagrange/1", %{
    tmp_dir: tmp
  } do
    starter = Path.join(tmp, "starter")
    write(starter, Lagrange.Platform.Starter.files("my_product", packages: "../packages"))

    assert Wiring.findings(starter) == []
    mix = File.read!(Path.join(starter, "mix.exs"))
    assert mix =~ ~s|System.get_env("LAGRANGE_PATH") \|\| Path.expand("..", __DIR__)|
    assert mix =~ ~s|{:lagrange_kernel, lagrange(:lagrange_kernel)}|
  end

  @tag scenario: "platform/FR-079/S2"
  @tag subject: "platform/FR-079/S2/task-compiles-the-product"
  test "the task compiles the product it upgrades, from the product's directory", %{
    tmp_dir: tmp
  } do
    product = Path.join(tmp, "compiled")

    # guards: with the suite's whole code path kept, consolidating protocols read every
    # beam of every dependency; on a loaded node that ran past the test timeout, and the
    # killed test left the node's cwd in a removed directory for every test after it
    write(product, %{
      "mix.exs" => """
      defmodule CompiledProduct.MixProject do
        use Mix.Project

        def project,
          do: [
            app: :compiled_product,
            version: "0.1.0",
            deps: [],
            prune_code_paths: false,
            consolidate_protocols: false
          ]
      end
      """,
      "lib/compiled_product.ex" => "defmodule CompiledProduct do\nend\n"
    })

    beam =
      Path.join(
        product,
        "_build/#{Mix.env()}/lib/compiled_product/ebin/Elixir.CompiledProduct.beam"
      )

    paths = :code.get_path()
    on_exit(fn -> :code.set_path(paths) end)

    ExUnit.CaptureIO.capture_io(fn ->
      Mix.Project.in_project(:compiled_product, product, fn _ ->
        Mix.Tasks.LagrangeKernel.Upgrade.run(["old", "new", "--yes"])
      end)
    end)

    assert File.exists?(beam)

    refute File.exists?(
             Path.join(product, "_build/#{Mix.env()}/lib/compiled_product/consolidated")
           )
  end

  @tag scenario: "platform/FR-079/S2"
  test "the upgrade moves a Reelsberry-shaped product off lagrange.exs, writing only product-owned keys",
       %{product: product} do
    write(product, %{"apps/product_app/lib/product_app/product.ex" => @definition})
    before = File.cd!(product, fn -> configs() end)
    refute Wiring.findings(product) == []

    File.cd!(product, fn ->
      Igniter.new()
      |> Igniter.compose_task("lagrange_kernel.upgrade", ["old", "new"])
      |> Igniter.do_or_dry_run(yes: true)
    end)

    assert Wiring.findings(product) == []
    refute File.exists?(Path.join(product, "lagrange.exs"))

    mix = File.read!(Path.join(product, "apps/product_app/mix.exs"))
    refute mix =~ "@lagrange"

    assert mix =~
             ~s|System.get_env("LAGRANGE_PATH") \|\| Path.expand("../../deps/lagrange", __DIR__)|

    helper = File.read!(Path.join(product, "apps/product_app/test/test_helper.exs"))
    assert helper =~ "LagrangeTestKit.start_platform(product: ProductApp.Product)"
    refute helper =~ "lagrange ="
    assert mix =~ ~s|test: "test --no-start"|

    gatehouse = File.read!(Path.join(product, ".gatehouse.exs"))
    refute gatehouse =~ "lagrange.exs"
    assert gatehouse =~ ~s|System.get_env("LAGRANGE_PATH") \|\| "deps/lagrange"|

    promoted = File.read!(Path.join(product, "apps/product_app/test/promoted/template_test.exs"))
    assert promoted =~ ~r/Lagrange\.Product\.framework_root\(\)\s+\|> Path\.join\("packages"\)/
    assert promoted =~ "~w(.gatehouse.exs)"

    release = File.read!(Path.join(product, "apps/product_app/lib/product_app/release.ex"))
    assert release =~ "Path.expand(Lagrange.Product.framework_root())"
    assert release =~ ~s|[".gatehouse.exs"]|

    after_ = File.cd!(product, fn -> configs() end)

    for env <- [:dev, :test, :prod],
        key <- [
          [:ash, :default_string_length_count],
          [:lagrange_kernel, :ash_domains],
          [:lagrange_engine, :ash_domains],
          [:lagrange_kernel, Lagrange.Tenancy.Tenant],
          [:lagrange_storage, Lagrange.Assets.Asset],
          [:lagrange_kernel, :repo],
          [:lagrange_resource, :tenant_source],
          [:lagrange_kernel, Lagrange.Tenancy.Lifecycle],
          [:lagrange_engine, Lagrange.Engine, :store]
        ] do
      assert get_in(after_[env], key) == get_in(before[env], key), "#{env} #{inspect(key)}"
    end

    assert get_in(after_.test, [:lagrange_kernel, :repo]) == ProductApp.Repo
    assert get_in(after_.test, [:lagrange_kernel, Lagrange.Platform.TestRepo]) == nil
    assert get_in(after_.test, [:lagrange_kernel, Lagrange.Webhooks]) == nil

    assert get_in(after_.test, [:lagrange_storage, Lagrange.Storage.Filesystem, :root]) ==
             Path.join(product, "tmp/storage")

    config = File.read!(Path.join(product, "config/config.exs"))
    refute config =~ ~r/AXONN_|TestRepo|TestSupport|Fixture/
    assert length(String.split(config, "\n")) - length(String.split(@config, "\n")) < 30
    refute File.read!(Path.join(product, "config/test.exs")) =~ "Lagrange.Engine.Store.Fake"
  end

  @tag scenario: "platform/FR-271/S4"
  test "platform/FR-271/S4 a literal pin is named", %{product: product} do
    pin =
      ~s|{:lagrange, git: "https://lagrange.invalid/lagrange.git", ref: "abc123", manager: :make, app: false, compile: false},\n      |

    mix_exs = Path.join(product, "mix.exs")

    File.write!(
      mix_exs,
      String.replace(File.read!(mix_exs), "[{:gatehouse", "[\n      " <> pin <> "{:gatehouse")
    )

    write(product, %{"apps/product_app/lib/product_app/product.ex" => @definition})

    assert [{"mix.exs", 10, _message}] =
             Enum.filter(Wiring.findings(product), &(elem(&1, 2) =~ "lagrange_source(git:"))

    File.cd!(product, fn ->
      Igniter.new()
      |> Igniter.compose_task("lagrange_kernel.upgrade", ["old", "new"])
      |> Igniter.do_or_dry_run(yes: true)
    end)

    assert File.read!(mix_exs) =~ "lagrange_source(git:"
    assert Wiring.findings(product) == []
  end

  @tag scenario: "platform/FR-079/S4"
  test "the upgrade keeps lagrange.exs while a source it cannot rewrite still names it", %{
    product: product
  } do
    locator = "apps/product_app/lib/product_app/locator.ex"

    write(product, %{
      locator => """
      defmodule ProductApp.Locator do
        def framework(root), do: root |> Path.join("lagrange.exs") |> File.read!()
      end
      """
    })

    config = File.read!(Path.join(product, "config/config.exs"))
    {stderr, status} = upgrade_exit(product)

    assert status == {:shutdown, 1}
    assert stderr =~ "#{locator}:2 names lagrange.exs, which the upgrade removes"
    assert File.exists?(Path.join(product, "lagrange.exs"))
    assert File.read!(Path.join(product, "config/config.exs")) == config

    assert {locator, 2, "names lagrange.exs, which the upgrade removes"} in Wiring.findings(
             product
           )
  end

  @tag subject: "platform/FR-090/own-work-in-a-helper-fails"
  test "a helper with work of its own exits non-zero, names the line and writes nothing", %{
    product: product
  } do
    helper = """
    ExUnit.configure(max_cases: 1)
    LagrangeTestKit.start(after: fn -> ProductApp.Seeds.run() end)
    """

    write(product, %{
      "apps/product_app/lib/product_app/product.ex" => @definition,
      "apps/product_app/test/test_helper.exs" => helper
    })

    config = File.read!(Path.join(product, "config/config.exs"))
    {stderr, status} = upgrade_exit(product)

    assert status == {:shutdown, 1}
    assert stderr =~ "apps/product_app/test/test_helper.exs:2"
    assert File.read!(Path.join(product, "apps/product_app/test/test_helper.exs")) == helper
    assert File.read!(Path.join(product, "config/config.exs")) == config
    assert File.exists?(Path.join(product, "lagrange.exs"))
  end

  @tag subject: "platform/FR-090/an-upgrade-with-nothing-left-returns"
  test "the upgrade returns when no source names lagrange.exs", %{product: product} do
    ExUnit.CaptureIO.capture_io(fn -> upgrade(product) end)

    refute File.exists?(Path.join(product, "lagrange.exs"))
    assert Wiring.findings(product) == []
  end

  # The task compiles first, and Mix holds that "already ran" per project. These runs stay
  # in the suite's project, whose compile from a product's directory would prune the suite's
  # code paths, so it runs here from the suite's own directory. The product's own compile
  # has its test below.
  defp upgrade(product) do
    Mix.Task.run("compile")
    File.cd!(product, fn -> Mix.Tasks.LagrangeKernel.Upgrade.run(["old", "new", "--yes"]) end)
  end

  defp upgrade_exit(product) do
    parent = self()

    stderr =
      ExUnit.CaptureIO.capture_io(:stderr, fn ->
        ExUnit.CaptureIO.capture_io(fn ->
          send(parent, {:exit, catch_exit(upgrade(product))})
        end)
      end)

    assert_received {:exit, status}
    {stderr, status}
  end

  @forms [
    {~S{"lagrange.exs" |> Code.eval_file() |> elem(0)}, ~S{"deps/lagrange"}},
    {~S{Code.eval_file("lagrange.exs") |> elem(0)}, ~S{"deps/lagrange"}},
    {~S{elem(Code.eval_file("lagrange.exs", __DIR__), 0)},
     ~S{Path.expand("deps/lagrange", __DIR__)}},
    {~S{elem(Code.eval_file("../../lagrange.exs", __DIR__), 0)},
     ~S{Path.expand("../../deps/lagrange", __DIR__)}},
    {~S{elem(Code.eval_file("lagrange.exs", @root), 0)}, ~S{Path.expand("deps/lagrange", @root)}},
    {~S{elem(Code.eval_file("lagrange.exs", root()), 0)},
     ~S{Path.expand("deps/lagrange", root())}},
    {~S{"../lagrange.exs" |> Path.expand(__DIR__) |> Code.eval_file() |> elem(0)},
     ~S{Path.expand("../deps/lagrange", __DIR__)}},
    {~S{@root |> Path.join("lagrange.exs") |> Code.eval_file() |> elem(0)},
     ~S{Path.expand("deps/lagrange", @root)}},
    {~S{elem(Code.eval_file(Path.join(@root, "lagrange.exs")), 0)},
     ~S{Path.expand("deps/lagrange", @root)}},
    {~S{elem(Code.eval_file(path("lagrange.exs")), 0)}, nil}
  ]

  @tag subject: "platform/FR-079/every-call-form-of-an-evaluation-is"
  test "every call form of an evaluation is found and rewritten", %{product: product} do
    File.cd!(product, fn ->
      for {form, default} <- @forms do
        source = """
        defmodule ProductApp.Framework do
          @root Path.expand("../..", __DIR__)
          def framework, do: #{form}
          def root, do: @root
          def path(file), do: Path.join(@root, file)
        end
        """

        lib = "apps/product_app/lib/product_app/framework.ex"
        assert [{^lib, 3, "evaluates lagrange.exs"}] = Wiring.file_findings(lib, source), form

        assert {:ok, rewritten, %{}} = Layout.transform(lib, source)
        assert rewritten =~ "def framework, do: Lagrange.Product.framework_root()", form
        assert Wiring.file_findings(lib, rewritten) == [], form

        mix = "apps/product_app/mix.exs"
        {:ok, inlined, %{}} = Layout.transform(mix, source)

        if default do
          assert inlined =~ ~s|System.get_env("LAGRANGE_PATH") \|\| #{default}|, form
          assert Wiring.file_findings(mix, inlined) == [], form
        else
          assert inlined == source
        end
      end
    end)
  end

  # guards: each reference a transform met read every framework package's mix file again
  # through the node's file server; on a loaded node one test's hundreds of reads ran past
  # the test timeout. A process reads them once per checkout.
  @tag subject: "Lagrange.Product.Upgrade.Layout.transform/2/repeat-reads-no-framework-mix-file"
  test "a repeated transform reads no framework package's mix file again", %{product: product} do
    File.cd!(product, fn ->
      {form, _default} = hd(@forms)
      source = "defmodule ProductApp.Framework do\n  def framework, do: #{form}\nend\n"
      # A source outside mix.exs and config/ asks whether its project uses the kernel.
      lib = "apps/product_app/lib/product_app/framework.ex"
      {:ok, rewritten, %{}} = Layout.transform(lib, source)

      server = Process.whereis(:file_server_2)
      me = self()
      :erlang.trace(server, true, [:receive])

      try do
        assert {:ok, ^rewritten, %{}} = Layout.transform(lib, source)
      after
        :erlang.trace(server, false, [:receive])
      end

      reads =
        Stream.repeatedly(fn ->
          receive do
            {:trace, ^server, :receive, {:"$gen_call", {^me, _}, request}} -> request
            {:trace, ^server, :receive, _other} -> :other
          after
            100 -> :done
          end
        end)
        |> Enum.take_while(&(&1 != :done))
        |> Enum.filter(&(is_tuple(&1) and elem(&1, 0) == :read_file))
        |> Enum.map(&to_string(elem(&1, 1)))

      assert Enum.filter(reads, &(&1 =~ ~r{packages/[^/]+/mix\.exs$})) == []
    end)
  end

  @tag subject: "platform/FR-079/an-app-reaching-the-kernel-through-another"
  test "an app reaching the kernel through another package calls framework_root/0", %{
    product: product
  } do
    write(product, %{
      "apps/billing_user/mix.exs" => ~s|defp deps, do: [{:lagrange_billing, path: "x"}]\n|,
      "apps/tools/mix.exs" => ~s|defp deps, do: [{:lagrange_host, path: "x"}]\n|
    })

    source = ~s|def framework, do: elem(Code.eval_file("lagrange.exs", __DIR__), 0)\n|

    File.cd!(product, fn ->
      assert {:ok, "def framework, do: Lagrange.Product.framework_root()\n", %{}} =
               Layout.transform("apps/billing_user/test/framework_test.exs", source)

      assert {:ok, tools, %{}} = Layout.transform("apps/tools/test/framework_test.exs", source)

      assert tools =~
               ~s|System.get_env("LAGRANGE_PATH") \|\| Path.expand("deps/lagrange", __DIR__)|
    end)
  end

  @tag subject: "platform/FR-079/an-attribute-only-the-evaluation-read-goes"
  test "an attribute only the evaluation read goes with it", %{product: product} do
    source = """
    defmodule ProductApp.Framework do
      @root Path.expand("../..", __DIR__)
      @framework elem(Code.eval_file("lagrange.exs", @root), 0)
      def framework, do: @framework
    end
    """

    {:ok, rewritten, %{}} =
      File.cd!(product, fn ->
        Layout.transform("apps/product_app/lib/product_app/framework.ex", source)
      end)

    refute rewritten =~ "@root"
    assert rewritten =~ "@framework Lagrange.Product.framework_root()"
  end

  @tag scenario: "platform/FR-079/S3"
  test "a reintroduced package config import is named by file and line", %{product: product} do
    File.cd!(product, fn ->
      Igniter.new()
      |> Igniter.compose_task("lagrange_kernel.upgrade", ["old", "new"])
      |> Igniter.do_or_dry_run(yes: true)
    end)

    path = Path.join(product, "config/config.exs")
    lines = path |> File.read!() |> String.split("\n")
    line = length(lines)

    File.write!(
      path,
      Enum.join(lines, "\n") <>
        ~s|import_config "../deps/lagrange/packages/lagrange_engine/config/config.exs"\n|
    )

    assert [{"config/config.exs", ^line, "imports config from outside config/"}] =
             Wiring.findings(product)
  end

  @tag subject: "Lagrange.Product.Wiring/a-package-priv-import-through-deps-paths"
  test "a package's priv file found through deps_paths passes; its config/ does not", %{
    tmp_dir: tmp
  } do
    import =
      &~s|import Config\nimport_config Path.join(Mix.Project.deps_paths()[:lagrange_kernel], "#{&1}")\n|

    root = Path.join(tmp, "imports")
    write(root, %{"config/config.exs" => import.("priv/config/dotenv.exs")})
    assert Wiring.findings(root) == []

    write(root, %{"config/config.exs" => import.("config/config.exs")})

    assert [{"config/config.exs", 2, "imports config from outside config/"}] =
             Wiring.findings(root)
  end

  @tag scenario: "platform/FR-079/S5"
  test "an app reaching observability through model access writes no domain row", %{
    product: product
  } do
    write(product, %{
      "apps/observer/mix.exs" => ~s|defp deps, do: [{:lagrange_model_access, path: "x"}]\n|
    })

    File.cd!(product, fn ->
      Igniter.new()
      |> Igniter.compose_task("lagrange_kernel.upgrade", ["old", "new"])
      |> Igniter.do_or_dry_run(yes: true)
    end)

    after_ = File.cd!(product, fn -> configs() end)

    assert get_in(after_.test, [:lagrange_observability, :ash_domains]) == nil
    assert get_in(after_.prod, [:lagrange_observability, :ash_domains]) == nil
  end

  @tag scenario: "platform/FR-079/S6"
  test "prose naming lagrange.exs is listed by file and line and left as written", %{
    product: product
  } do
    readme = "Point the framework checkout at it.\nThe checkout path lives in lagrange.exs.\n"
    note = "defmodule ProductApp.Note do\n  # lagrange.exs used to name the checkout\nend\n"

    write(product, %{
      "README.md" => readme,
      "openspec/config.yaml" => "context: |\n  read lagrange.exs first\n",
      "apps/product_app/lib/product_app/note.ex" => note
    })

    File.cd!(product, fn ->
      Igniter.new()
      |> Igniter.compose_task("lagrange_kernel.upgrade", ["old", "new"])
      |> Igniter.do_or_dry_run(yes: true)
    end)

    assert Wiring.findings(product) == []
    assert File.read!(Path.join(product, "README.md")) == readme

    assert [
             {"README.md", 2, "mentions lagrange.exs in prose; reword it by hand"},
             {"apps/product_app/lib/product_app/note.ex", 2, _},
             {"openspec/config.yaml", 2, _}
           ] = Enum.sort(Wiring.prose_findings(product))
  end

  defp configs do
    for env <- [:dev, :test, :prod], into: %{} do
      {env, Config.Reader.read!("config/config.exs", env: env)}
    end
  end

  describe "testing/FR-920/S3" do
    @describetag scenario: "testing/FR-920/S3"

    setup do
      root = Path.join(System.tmp_dir!(), "wiring-#{System.unique_integer([:positive])}")
      on_exit(fn -> File.rm_rf!(root) end)
      {:ok, root: root}
    end

    @tag subject: "testing/FR-920/S3/test-alias-no-start"
    test "a suite with no test alias passing --no-start is named by its file", %{root: root} do
      on_kit = "LagrangeTestKit.start_platform(product: Held.Product)\n"

      write(root, %{
        "apps/held/test/test_helper.exs" => on_kit,
        "apps/held/mix.exs" => ~S'def aliases, do: [test: "test --no-start"]',
        "apps/listed/test/test_helper.exs" => on_kit,
        "apps/listed/mix.exs" => ~S'def aliases, do: [test: ["ecto.create", "test --no-start"]]',
        "apps/bare/test/test_helper.exs" => on_kit,
        "apps/bare/mix.exs" => ~S'def aliases, do: [precommit: "gatehouse.precommit"]',
        "apps/requiring/test/test_helper.exs" =>
          ~S'Code.require_file("../../bare/test/test_helper.exs", __DIR__)',
        "apps/requiring/mix.exs" => ~S'def aliases, do: [test: "test --no-start"]',
        "mix.exs" => ~S'def aliases, do: [test: &test_each_app/1]'
      })

      assert [{"apps/bare/mix.exs", 1, message}] = Wiring.findings(root)
      assert message =~ "--no-start"
    end

    @tag subject: "testing/FR-920/S3/function-alias"
    test "a test alias naming a function is read through that function", %{root: root} do
      on_kit = "LagrangeTestKit.start_platform(product: Held.Product)\n"

      write(root, %{
        "apps/run/test/test_helper.exs" => on_kit,
        "apps/run/mix.exs" => ~S"""
        def aliases, do: [test: &suite/1]
        defp suite(args), do: Mix.Task.run("test", ["--no-start" | args])
        """,
        "apps/rerun/test/test_helper.exs" => on_kit,
        "apps/rerun/mix.exs" => ~S"""
        def aliases, do: [test: [&suite/1]]

        defp suite(args) do
          if "--no-compile" in args, do: Mix.Task.run("loadpaths", ["--no-deps-check"])
          Mix.Task.rerun("my.container", ["--suite-dir", __DIR__, "--no-start" | args])
        end
        """,
        "apps/starting/test/test_helper.exs" => on_kit,
        "apps/starting/mix.exs" => ~S"""
        def aliases, do: [test: &suite/1]
        defp suite(args), do: Mix.Task.run("test", args)
        """,
        "apps/asking/test/test_helper.exs" => on_kit,
        "apps/asking/mix.exs" => ~S"""
        def aliases, do: [test: &suite/1]

        defp suite(args) do
          if "--no-start" in args, do: IO.puts("not starting")
          Mix.Task.run("test", args)
        end
        """,
        "apps/elsewhere/test/test_helper.exs" => on_kit,
        "apps/elsewhere/mix.exs" => ~S"""
        def aliases, do: [test: &suite/1]
        defp suite(args), do: Mix.Task.run("test", args)
        defp other(args), do: Mix.Task.run("test", ["--no-start" | args])
        """,
        "apps/remote/test/test_helper.exs" => on_kit,
        "apps/remote/mix.exs" => ~S"def aliases, do: [test: &Own.suite/1]"
      })

      assert [
               "apps/asking/mix.exs",
               "apps/elsewhere/mix.exs",
               "apps/remote/mix.exs",
               "apps/starting/mix.exs"
             ] =
               root |> Wiring.findings() |> Enum.map(&elem(&1, 0)) |> Enum.sort()
    end

    @tag subject: "testing/FR-920/S3/plain-exunit-keeps-its-start"
    test "a suite on plain ExUnit needs no such alias, since its application must start", %{
      root: root
    } do
      write(root, %{
        "test/test_helper.exs" => "ExUnit.start()\n",
        "mix.exs" => ~S'def aliases, do: [precommit: "gatehouse.precommit"]'
      })

      assert Wiring.findings(root) == []
    end
  end

  describe "the product's shape (platform/FR-093)" do
    setup do
      root = Path.join(System.tmp_dir!(), "shape_#{System.unique_integer([:positive])}")
      on_exit(fn -> File.rm_rf!(root) end)

      write(root, %{
        "lib/product_app/product.ex" => product(""),
        "lib/product_app/repo.ex" => """
        defmodule ProductApp.Repo do
          use Lagrange.Platform.Repo, otp_app: :product_app
        end
        """,
        "lib/product_app/application.ex" =>
          application("[{Lagrange.Platform, []}, ProductApp.Endpoint]"),
        ".gatehouse.exs" => ~s([graph: [contexts: "contexts.exs"]]\n),
        "CLAUDE.md" => "@AGENTS.md\n",
        "AGENTS.md" => "# Agents\n"
      })

      %{root: root}
    end

    @tag subject: "platform/FR-093/the-standard-shape-has-no-findings"
    test "the standard shape has no findings", %{root: root} do
      assert Wiring.findings(root) == []
    end

    @tag scenario: "platform/FR-093/S1"
    test "a definition module under another name names it and the standard name", %{root: root} do
      File.rm!(Path.join(root, "lib/product_app/product.ex"))

      write(root, %{
        "lib/product_app/build/builder.ex" => """
        defmodule ProductApp.Builder do
          use Lagrange.Product
        end
        """
      })

      assert [{"lib/product_app/build/builder.ex", 2, message}] = Wiring.findings(root)
      assert message =~ "ProductApp.Builder"
      assert message =~ "ProductApp.Product at lib/product_app/product.ex"
    end

    @tag subject: "platform/FR-093/the-right-name-at-the-wrong-path"
    test "the right name at the wrong path is a finding, in an umbrella too", %{root: root} do
      File.rm_rf!(Path.join(root, "lib"))

      write(root, %{
        "apps/product_app/lib/product_app/definition/product.ex" => """
        defmodule ProductApp.Product do
          use Lagrange.Product
        end
        """
      })

      assert [{"apps/product_app/lib/product_app/definition/product.ex", 2, message}] =
               Wiring.findings(root)

      assert message =~ "apps/product_app/lib/product_app/product.ex"
    end

    @tag scenario: "platform/FR-093/S2"
    test "a child kept with a reason is not named; one without is", %{root: root} do
      write(root, %{
        "lib/product_app/application.ex" =>
          application("[Kept.Cache, {Other.Worker, name: Other}]"),
        "lib/product_app/product.ex" =>
          product(
            ~s[departures do\n    departure Kept.Cache, "Owns the table the jobs fill"\n  end]
          )
      })

      assert [{"lib/product_app/application.ex", _line, message}] = Wiring.findings(root)
      assert message =~ "Other.Worker"
      refute message =~ "Kept.Cache"
    end

    @tag subject: "platform/FR-093/every-way-a-child-list-is-written"
    test "every way a child list is written is read", %{root: root} do
      write(root, %{
        "lib/product_app/application.ex" => """
        defmodule ProductApp.Application do
          use Application

          def start(_type, _args) do
            :ok = warn()
            release_children() |> Supervisor.start_link(strategy: :one_for_one)
          end

          def release_children, do: children() ++ optional()

          defp children do
            [Listed.One, Supervisor.child_spec({Spec.Two, []}, id: :two), guarded(Wrapped.Three) | tail()]
          end

          defp tail, do: Lagrange.Product.Extra.children(Repo, [Domain.NotAChild])

          defp optional do
            if enabled?(), do: [Branch.Four], else: []
          end
        end
        """
      })

      names = for {_path, _line, message} <- Wiring.findings(root), do: message

      for child <- ~w(Listed.One Spec.Two Wrapped.Three Branch.Four) do
        assert Enum.any?(names, &(&1 =~ child)), child
      end

      assert length(names) == 4
    end

    @tag subject: "platform/FR-093/contexts-agent-document-repo-options"
    test "the contexts location, the agent document and the repo's options", %{root: root} do
      write(root, %{
        ".gatehouse.exs" => ~s([\n  graph: [contexts: "ops/contexts.exs"]\n]\n),
        "CLAUDE.md" => "# Its own text\n",
        "lib/product_app/repo.ex" => """
        defmodule ProductApp.Repo do
          use Lagrange.Platform.Repo, otp_app: :product_app, pool_size: 3
        end
        """
      })

      assert [
               {".gatehouse.exs", 2, contexts},
               {"CLAUDE.md", 1, agent_doc},
               {"lib/product_app/repo.ex", 2, repo}
             ] = Wiring.findings(root)

      assert contexts =~ "ops/contexts.exs"
      assert agent_doc =~ "@AGENTS.md"
      assert repo =~ "pool_size"

      write(root, %{
        "lib/product_app/product.ex" =>
          product(~s"""
          departures do
              departure :contexts, "One hundred and sixty seven lines"
              departure :agent_doc, "Written for one reader"
              departure :repo, "Pool sized by the host"
            end
          """)
      })

      assert Wiring.findings(root) == []
    end

    @tag scenario: "platform/FR-322/S1"
    test "a kit child started by hand is reported with its extension", %{root: root} do
      write_kit_product(root, "extension LagrangeAdminWeb.Extension")

      assert [{"apps/product_web/lib/product_web/application.ex", line, message}] =
               Wiring.findings(root, contributed: kit_children())

      assert line > 0
      assert message =~ "LagrangeWeb.IdentityAnnouncement"
      assert message =~ "LagrangeWeb.Extension"
      assert message =~ "does not list it"
    end

    @tag scenario: "platform/FR-322/S2"
    test "a kit left out on purpose reports nothing for its child", %{root: root} do
      write_kit_product(root, "leaves_out [LagrangeWeb.Extension]")

      refute Enum.any?(
               Wiring.findings(root, contributed: kit_children()),
               fn {_path, _line, message} -> message =~ "LagrangeWeb.IdentityAnnouncement" end
             )
    end

    defp kit_children, do: %{"LagrangeWeb.IdentityAnnouncement" => "LagrangeWeb.Extension"}

    defp write_kit_product(root, section) do
      write(root, %{
        "lib/product_app/product.ex" =>
          product(~s"""
          extensions do
              #{section}
            end

            departures do
              departure LagrangeWeb.IdentityAnnouncement, "Announces the identity"
            end
          """),
        "apps/product_web/lib/product_web/application.ex" => """
        defmodule ProductWeb.Application do
          use Application

          def start(_type, _args) do
            children = [LagrangeWeb.IdentityAnnouncement, ProductWeb.Endpoint]
            Supervisor.start_link(children, strategy: :one_for_one)
          end
        end
        """
      })
    end

    @tag subject: "platform/FR-093/a-departure-compiles-onto-the-definition"
    test "a departure compiles onto the definition" do
      assert [%Lagrange.Product.Departure{subject: :contexts, reason: "Kept"}] =
               Spark.Dsl.Extension.get_entities(__MODULE__.Departing, [:departures])
    end

    defp product(body) do
      """
      defmodule ProductApp.Product do
        use Lagrange.Product

        #{body}
      end
      """
    end

    defp application(children) do
      """
      defmodule ProductApp.Application do
        use Application

        def start(_type, _args) do
          children = #{children}
          Supervisor.start_link(children, strategy: :one_for_one)
        end
      end
      """
    end
  end

  defp path_findings(root) do
    for {path, _line, _message} = finding <- Wiring.findings(root),
        hd(Path.split(path)) in ["config", "apps"] and not String.ends_with?(path, "mix.exs"),
        do: finding
  end

  @tag subject: "platform/FR-331/S1"
  test "a config read of the variable is named", %{tmp_dir: tmp} do
    product = Path.join(tmp, "config_read")

    write(product, %{
      "config/config.exs" => """
      import Config

      lagrange = System.get_env("LAGRANGE_PATH")
      config :esbuild, web: [cd: lagrange]
      """
    })

    assert [{"config/config.exs", 3, message}] = path_findings(product)
    assert message =~ "Mix.Project.deps_paths()"
  end

  @tag subject: "platform/FR-331/S2"
  test "a stylesheet source into the checkout is named", %{tmp_dir: tmp} do
    product = Path.join(tmp, "stylesheet")

    write(product, %{
      "apps/web/assets/css/app.css" => """
      @import "tailwindcss" source(none);
      @source "../../../../deps/lagrange/packages/lagrange_admin_kit/lib";
      """
    })

    assert [{"apps/web/assets/css/app.css", 2, message}] = path_findings(product)
    assert message =~ ~s(@import "./lagrange_sources.css";)
  end

  @tag subject: "platform/FR-331/S3"
  test "the dependency-path form is not named", %{tmp_dir: tmp} do
    product = Path.join(tmp, "dependency_paths")

    write(product, %{
      "config/config.exs" => """
      import Config

      config :esbuild,
        web: [args: ["--alias:lagrange_web_kit=\#{Mix.Project.deps_paths()[:lagrange_web_kit]}/assets"]]
      """,
      "apps/web/assets/css/app.css" => """
      @import "tailwindcss" source(none);
      @import "./lagrange_sources.css";
      """,
      "apps/web/assets/css/lagrange_sources.css" =>
        ~s(@source "../../../../deps/lagrange/packages/lagrange_web_kit/lib";\n)
    })

    assert path_findings(product) == []
  end

  @tag subject: "platform/FR-318/S3"
  test "a hand path into the checkout and an env beside the call are named", %{tmp_dir: tmp} do
    product = Path.join(tmp, "hand_forms")

    write(product, %{
      "apps/engine/mix.exs" => """
      defmodule Engine.MixProject do
        use Mix.Project

        def project, do: [app: :engine, deps: deps()]

        defp deps do
          [
            {:lagrange_engine, path: "../../deps/lagrange/packages/lagrange_engine"},
            {:lagrange_kernel, lagrange(:lagrange_kernel) ++ [env: :test]},
            {:lagrange_storage, lagrange(:lagrange_storage)},
            {:sibling, path: "../sibling"}
          ]
        end
      end
      """
    })

    assert [{"apps/engine/mix.exs", 8, path}, {"apps/engine/mix.exs", 9, env}] =
             Enum.filter(Wiring.findings(product), &String.ends_with?(elem(&1, 0), "mix.exs"))

    assert path =~ "lagrange(:lagrange_engine)"
    assert env =~ "lagrange(:lagrange_kernel)"
  end

  defp write(root, files) do
    for {path, contents} <- files do
      target = Path.join(root, path)
      File.mkdir_p!(Path.dirname(target))
      File.write!(target, contents)
    end
  end
end
