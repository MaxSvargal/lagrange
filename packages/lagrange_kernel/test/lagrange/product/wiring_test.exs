defmodule Lagrange.Product.WiringTest do
  @moduledoc "A product knows the framework checkout only to resolve its dependencies (`platform/FR-079`)."
  # Sync: node_cwd -- the upgrade reads the product from the working directory, which the test changes
  use ExUnit.Case, async: false
  @moduletag :tmp_dir

  alias Lagrange.Product.Wiring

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

    @lagrange "../../lagrange.exs" |> Path.expand(__DIR__) |> Code.eval_file() |> elem(0)

    def project, do: [app: :product_app, deps: deps()]

    defp deps, do: [{:lagrange_engine, path: lagrange("lagrange_engine")}]

    defp lagrange(package), do: Path.join([@lagrange, "packages", package])
  end
  """

  @config """
  import Config

  config :product_app, ecto_repos: [ProductApp.Repo]

  lagrange = "../lagrange.exs" |> Path.expand(__DIR__) |> Code.eval_file() |> elem(0)

  # Absent only until the first `mix deps.get` fetches Lagrange.
  framework_configs =
    for file <-
          if(config_env() == :test,
            do: ~w(lagrange_engine/config/config.exs lagrange_engine/config/test_with_platform.exs),
            else: ~w(lagrange_platform/config/config.exs lagrange_engine/config/config.exs)
          ),
        path = Path.join(lagrange, "packages/\#{file}"),
        File.exists?(path),
        do: path

  for path <- framework_configs, do: import_config(path)

  config :lagrange_resource, repo: ProductApp.Repo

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

    @packages "../../../lagrange.exs"
              |> Path.expand(__DIR__)
              |> Code.eval_file()
              |> elem(0)
              |> Path.join("packages")
  end
  """

  setup %{tmp_dir: tmp} do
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
      "apps/product_app/test/promoted/template_test.exs" => @promoted
    })

    %{product: tmp}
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
    assert mix =~ ~s|{:lagrange_kernel, path: lagrange("lagrange_kernel"), env: Mix.env()}|
  end

  @tag scenario: "platform/FR-079/S2"
  test "the upgrade moves a Reelsberry-shaped product off lagrange.exs, writing only product-owned keys",
       %{product: product} do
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
    assert helper =~ "LagrangeTestKit.migration_paths()"
    refute helper =~ "lagrange ="

    gatehouse = File.read!(Path.join(product, ".gatehouse.exs"))
    refute gatehouse =~ "lagrange.exs"
    assert gatehouse =~ ~s|System.get_env("LAGRANGE_PATH") \|\| "deps/lagrange"|

    assert File.read!(Path.join(product, "apps/product_app/test/promoted/template_test.exs")) =~
             ~s|Path.expand("../../../deps/lagrange", __DIR__)|

    after_ = File.cd!(product, fn -> configs() end)

    for env <- [:dev, :test, :prod],
        key <- [
          [:ash, :default_string_length_count],
          [:lagrange_kernel, :ash_domains],
          [:lagrange_engine, :ash_domains],
          [:lagrange_kernel, Lagrange.Tenancy.Tenant],
          [:lagrange_storage, Lagrange.Assets.Asset],
          [:lagrange_resource, :repo],
          [:lagrange_resource, :tenant_source],
          [:lagrange_kernel, Lagrange.Tenancy.Lifecycle],
          [:lagrange_engine, Lagrange.Engine, :store]
        ] do
      assert get_in(after_[env], key) == get_in(before[env], key), "#{env} #{inspect(key)}"
    end

    assert get_in(after_.test, [:lagrange_resource, :repo]) == ProductApp.Repo
    assert get_in(after_.test, [:lagrange_kernel, Lagrange.Platform.TestRepo]) == nil
    assert get_in(after_.test, [:lagrange_kernel, Lagrange.Webhooks]) == nil

    assert get_in(after_.test, [:lagrange_storage, Lagrange.Storage.Filesystem, :root]) ==
             Path.join(product, "tmp/storage")

    config = File.read!(Path.join(product, "config/config.exs"))
    refute config =~ ~r/AXONN_|TestRepo|TestSupport|Fixture/
    assert length(String.split(config, "\n")) - length(String.split(@config, "\n")) < 30
    assert File.read!(Path.join(product, "config/test.exs")) =~ "Lagrange.Engine.Store.Fake"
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

  defp configs do
    for env <- [:dev, :test, :prod], into: %{} do
      {env, Config.Reader.read!("config/config.exs", env: env)}
    end
  end

  defp write(root, files) do
    for {path, contents} <- files do
      target = Path.join(root, path)
      File.mkdir_p!(Path.dirname(target))
      File.write!(target, contents)
    end
  end
end
