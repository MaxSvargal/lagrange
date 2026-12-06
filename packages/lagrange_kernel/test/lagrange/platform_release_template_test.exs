defmodule Lagrange.Platform.Release.TemplateTest do
  @moduledoc "`Lagrange.Platform.Release.Template.build/2`: the migrations a product suite's template build runs."
  # Sync: node_global -- it builds templates on the shared server under the role lock
  use ExUnit.Case, async: false

  alias Lagrange.Platform.Release.Template
  alias Lagrange.Platform.RowLevelSecurity
  alias LagrangeTestKit.Database

  @packages Path.expand("../../..", __DIR__)

  describe "testing/FR-921/S1" do
    @describetag scenario: "testing/FR-921/S1"

    @tag subject: "testing/FR-921/S1"
    test "the template's build hands the running suite's role to its repo" do
      {_dir, _args, env} = Template.build(product_paths(), Mix.Project.deps_path(), "shop_app")

      assert {"LAGRANGE_TEST_DB_USER", "shop_app"} in env
    end
  end

  @tag subject: "Lagrange.Platform.Release.Template.build/3/owner-builds"
  test "with two roles the build connects, migrates and owns as the owner" do
    {_dir, _args, env} =
      Template.build(product_paths(), Mix.Project.deps_path(),
        owner: "shop_owner",
        app: [username: "shop_app", password: "secret"]
      )

    assert {"LAGRANGE_TEST_DB_USER", "shop_owner"} in env
    refute Enum.any?(env, &match?({_, "shop_app"}, &1))
  end

  describe "testing/FR-921/S2" do
    @describetag scenario: "testing/FR-921/S2"

    # Each build takes the shared server's role lock, which every run's
    # template build on this machine holds while it migrates: behind another
    # suite's build at load average 45 the wait passed 60 s (seed 509640).
    @tag timeout: 600_000
    @tag subject: "testing/FR-921/S2"
    test "two roles on one server name two templates, and neither fails on the other's role" do
      if System.get_env("DATABASE_URL"), do: flunk("needs the kit's own test server")

      files = Lagrange.Platform.Release.template_files()
      assert Database.template_name(files, "one_app") != Database.template_name(files, "two_app")

      suffix = System.unique_integer([:positive])

      for role <- ["fr921_a_#{suffix}", "fr921_b_#{suffix}"] do
        {:run, run} =
          Database.open(%{}, "fr921",
            template: files,
            role: role,
            build: fn url -> create_with_role(url, role) end
          )

        try do
          assert owner(run.url) == role
        after
          Database.close(run)
          drop_template(run, Database.template_name(files, role), role)
        end
      end
    end
  end

  defp create_with_role(url, role) do
    uri = URI.parse(url)
    "/" <> database = uri.path
    {:ok, conn} = Postgrex.start_link(options(uri, "postgres"))
    Postgrex.query!(conn, ~s(CREATE ROLE "#{role}"), [])
    Postgrex.query!(conn, ~s(CREATE DATABASE "#{database}" OWNER "#{role}"), [])
    GenServer.stop(conn)
  end

  defp owner(url) do
    uri = URI.parse(url)
    "/" <> database = uri.path
    {:ok, conn} = Postgrex.start_link(options(uri, "postgres"))

    %{rows: [[owner]]} =
      Postgrex.query!(
        conn,
        "SELECT pg_get_userbyid(datdba) FROM pg_database WHERE datname = $1",
        [database]
      )

    GenServer.stop(conn)
    owner
  end

  defp drop_template(%{url: url}, template, role) do
    {:ok, conn} = Postgrex.start_link(options(URI.parse(url), "postgres"))
    Postgrex.query!(conn, ~s(ALTER DATABASE "#{template}" WITH IS_TEMPLATE false), [])
    Postgrex.query!(conn, ~s(DROP DATABASE IF EXISTS "#{template}" WITH \(FORCE\)), [])
    Postgrex.query!(conn, ~s(DROP ROLE IF EXISTS "#{role}"), [])
    GenServer.stop(conn)
  end

  defp options(%URI{host: host, port: port, userinfo: userinfo}, database) do
    [user, pass] = String.split(userinfo, ":")
    [hostname: host, port: port, username: user, password: pass, database: database]
  end

  defp product_paths do
    Enum.map(
      ~w(lagrange_kernel/priv/repo lagrange_billing/priv/repo lagrange_storage/priv/repo
         lagrange_model_access/priv/repo lagrange_engine/priv/repo
         lagrange_observability/priv/repo lagrange_kernel/dev/standalone),
      &Path.join([@packages, &1, "migrations"])
    )
  end

  defp migration_paths(args),
    do:
      args
      |> Enum.chunk_every(2, 1, :discard)
      |> Enum.flat_map(fn
        ["--migrations-path", path] -> [path]
        _ -> []
      end)

  @tag subject: "Lagrange.Platform.Release.Template.build/2/own-build-path"
  test "the build compiles into a build path of its own, not the package's shared one" do
    {dir, _args, env} = Template.build(product_paths(), Mix.Project.deps_path())

    assert {"MIX_BUILD_PATH", build} = List.keyfind(env, "MIX_BUILD_PATH", 0)
    refute Path.expand(build) in [Path.join(dir, "_build/test"), Mix.Project.build_path()]
  end

  @tag subject: "Lagrange.Platform.Release.Template.build/2/migrates-every-tenant-table"
  test "a product-style path list still migrates every tenant table the build's config declares" do
    {_dir, args, _env} = Template.build(product_paths(), Mix.Project.deps_path())

    sources =
      args
      |> migration_paths()
      |> Enum.flat_map(&Path.wildcard(Path.join(&1, "*.exs")))
      |> Enum.map_join("\n", &File.read!/1)

    missing =
      Enum.reject(RowLevelSecurity.tables(), &(sources =~ ~r/table\(:#{&1}\b|table\("#{&1}"/))

    assert "test_token_counters" in RowLevelSecurity.tables()
    assert missing == []
  end

  @tag subject: "Lagrange.Platform.Release.Template.build/2/version-collision-names-both-files"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a product migration sharing a version with a framework one stops the build, naming both",
       %{tmp_dir: dir} do
    [framework] =
      Path.wildcard(
        Path.join(
          @packages,
          "lagrange_kernel/test/support/migrations/*_add_test_token_counters.exs"
        )
      )

    version = framework |> Path.basename() |> String.split("_") |> hd()
    product = Path.join(dir, "#{version}_add_widgets.exs")
    File.write!(product, "")

    message =
      assert_raise(ArgumentError, fn ->
        Template.build([dir | product_paths()], Mix.Project.deps_path())
      end).message

    assert message =~ "migration version #{version}"
    assert message =~ product
    assert message =~ framework
  end

  defp lock(dir, name, ash, boundary) do
    path = Path.join(dir, name)

    File.write!(path, """
    %{
      "ash": {:hex, :ash, "#{ash}", "x", [:mix], [], "hexpm", "y"},
      "boundary": {:hex, :boundary, "#{boundary}", "x", [:mix], [], "hexpm", "y"},
      "jason": {:hex, :jason, "1.4.4", "x", [:mix], [], "hexpm", "y"}
    }
    """)

    path
  end

  @tag subject: "Lagrange.Platform.Release.Template.build/3/lock-drift-message"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "two locks that differ on ash are named with both versions and the fix", %{tmp_dir: dir} do
    product = lock(dir, "product.lock", "3.37.2", "0.12.0")
    kernel = lock(dir, "kernel.lock", "3.37.7", "0.12.0")

    assert [{"ash", "3.37.2", "3.37.7"}] = drift = Template.lock_drift(product, kernel)
    message = Template.drift_message(drift)

    assert message =~ "ash"
    assert message =~ "3.37.2"
    assert message =~ "3.37.7"
    assert message =~ "mix deps.update ash"
    assert Template.lock_drift(product, product) == []
  end

  defp lock_of(dir, name, versions) do
    path = Path.join(dir, name)

    entries =
      Enum.map_join(versions, ",\n", fn {package, version} ->
        ~s|  "#{package}": {:hex, :#{package}, "#{version}", "x", [:mix], [], "hexpm", "y"}|
      end)

    File.write!(path, "%{\n#{entries}\n}\n")
    path
  end

  @tag subject: "platform/FR-320/S1"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a patch drift in any dependency is reported with both versions and the build goes on",
       %{tmp_dir: dir} do
    product = lock_of(dir, "product.lock", rewrite: "1.3.1", phoenix: "1.8.17", jason: "1.4.4")
    kernel = lock_of(dir, "kernel.lock", rewrite: "1.3.0", phoenix: "1.8.16", jason: "1.4.4")

    assert [{"phoenix", "1.8.17", "1.8.16"}, {"rewrite", "1.3.1", "1.3.0"}] =
             drift = Template.lock_drift(product, kernel)

    lines = drift |> Template.drift_message() |> String.split("\n")
    assert length(lines) == 2
    assert Enum.any?(lines, &(&1 =~ "rewrite" and &1 =~ "1.3.1" and &1 =~ "1.3.0"))
    assert Enum.any?(lines, &(&1 =~ "phoenix" and &1 =~ "1.8.17" and &1 =~ "1.8.16"))

    deps = Path.join(dir, "deps")
    File.mkdir_p!(Path.join(deps, "rewrite"))
    File.mkdir_p!(Path.join(deps, "phoenix"))
    File.mkdir_p!(Path.join(deps, "jason"))
    assert Template.resolve!(product, kernel, deps) == :ok
  end

  @tag subject: "platform/FR-320/S2"
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a locked dependency missing from deps stops the build naming the fetch", %{tmp_dir: dir} do
    product = lock_of(dir, "product.lock", rewrite: "1.3.1", jason: "1.4.4")
    kernel = lock_of(dir, "kernel.lock", rewrite: "1.3.0", jason: "1.4.4")
    deps = Path.join(dir, "deps")
    File.mkdir_p!(Path.join(deps, "jason"))

    error = assert_raise RuntimeError, fn -> Template.resolve!(product, kernel, deps) end
    assert error.message =~ "rewrite"
    assert error.message =~ "mix deps.get"
    refute error.message =~ "jason"
  end

  @tag subject: "Lagrange.Platform.Release.Template.build/3/product-lock"
  test "the build resolves from the product's lock" do
    {_dir, _args, env} = Template.build(product_paths(), Mix.Project.deps_path())
    lock = Path.expand(Mix.Project.config()[:lockfile] || "mix.lock")
    assert {"LAGRANGE_TEMPLATE_LOCKFILE", lock} in env
  end

  @standalone Lagrange.Platform.Standalone

  @tag subject: "Lagrange.Platform.Release.Template.build/3/standalone-migration"
  test "the build adds no standalone migration, and the kit lists it only while the standalone project is in use" do
    {_dir, args, _env} = Template.build([], Mix.Project.deps_path())
    in_use? = Code.ensure_loaded?(@standalone) and @standalone.project_in_use?()
    listed = Enum.filter(LagrangeTestKit.migration_paths(), &(&1 =~ "dev/standalone"))

    assert Enum.filter(migration_paths(args), &(&1 =~ "dev/standalone")) == []
    assert listed != [] == in_use?
  end
end
