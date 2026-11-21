defmodule Mix.Tasks.LagrangeKernel.InstallTest do
  @moduledoc "`mix lagrange_kernel.install` writes a starter product, or edits an existing one (`platform/FR-065`, `platform/FR-074`)."
  # Sync: node_global -- Igniter's project build disturbs the shared Mix and code state the async suites read.
  use ExUnit.Case, async: false

  import Igniter.Test

  @starter ~w(
    lib/test/product.ex
    lib/test/application.ex
    lib/test/repo.ex
    lib/test/notes.ex
    lib/test/notes/note.ex
    lib/test/summarize.ex
    lib/test/summarize/summarizer.ex
    lib/test/pipelines.ex
    priv/repo/migrations/20261025120000_create_notes.exs
    test/test/summarize_test.exs
    ops/host.exs
    ops/ansible/inventory/hosts.yml
  )

  @tag subject: "platform/FR-065/writes-the-declaration-boot-repo-note-and-the-summarize"
  test "writes the declaration, boot, repo, Note and the summarize pipeline" do
    igniter = Igniter.compose_task(test_project(), "lagrange_kernel.install", [])

    for path <- @starter, do: assert_creates(igniter, path)

    assert_has_patch(igniter, "mix.exs", """
    + |      mod: {Test.Application, []}
    """)

    assert_creates(igniter, "config/config.exs", file_contents("config/config.exs"))
    assert file_contents("config/config.exs") =~ "config :lagrange_kernel, product: Test.Product"
    assert_creates(igniter, "lib/test/summarize.ex", file_contents("lib/test/summarize.ex"))

    assert file_contents("test/test_helper.exs") =~ "start_platform(product: Test.Product)"
    refute file_contents("config/test.exs") =~ "LAGRANGE_TEST_DB_USER"
    assert_creates(igniter, "config/prod.exs", file_contents("config/prod.exs"))
    assert file_contents("config/prod.exs") =~ "config :swoosh, :api_client, Swoosh.ApiClient.Req"
  end

  @tag subject: "platform/FR-065/packages-takes-the-frameworks-packages-by-path"
  test "--packages takes the framework's packages by path" do
    igniter =
      Igniter.compose_task(test_project(), "lagrange_platform.install", [
        "--packages",
        "../packages"
      ])

    assert_has_patch(igniter, "mix.exs", """
    + |      {:lagrange_engine, path: lagrange("lagrange_engine"), env: Mix.env()},
    """)

    assert source(igniter, "mix.exs") =~
             ~s|defp lagrange(package)|

    assert source(igniter, "mix.exs") =~
             ~s|System.get_env("LAGRANGE_PATH") \|\| Path.expand("..", __DIR__)|
  end

  @existing """
  defmodule Test.MixProject do
    use Mix.Project

    def project do
      [app: :test, version: "0.1.0", deps: deps()]
    end

    def application do
      [mod: {Test.Boot, []}, extra_applications: [:logger]]
    end

    defp deps do
      [
        {:jason, "~> 1.4"},
        {:lagrange_engine, "~> 0.0.9"}
      ]
    end
  end
  """

  @tag subject: "Mix.Tasks.LagrangeKernel.Install/edits-an-existing-project"
  test "an existing project keeps its own dependencies, mod and config keys" do
    igniter =
      [
        files: %{
          "mix.exs" => @existing,
          "config/config.exs" =>
            "import Config\n\nconfig :lagrange_kernel, product: Mine.Product\n",
          "lib/test/repo.ex" => "defmodule Test.Repo do\nend\n"
        }
      ]
      |> test_project()
      |> Igniter.compose_task("lagrange_kernel.install", [])

    assert Igniter.Project.Deps.get_dep(igniter, :jason) == {:ok, ~s({:jason, "~> 1.4"})}

    assert Igniter.Project.Deps.get_dep(igniter, :lagrange_engine) ==
             {:ok, ~s({:lagrange_engine, "~> 0.0.9"})}

    assert {:ok, "{:lagrange_kernel" <> _} =
             Igniter.Project.Deps.get_dep(igniter, :lagrange_kernel)

    mix = source(igniter, "mix.exs")
    assert mix =~ "mod: {Test.Boot, []}"
    assert mix =~ "elixirc_paths: elixirc_paths(Mix.env())"
    assert mix =~ "defp elixirc_paths(:test) do"

    config = source(igniter, "config/config.exs")
    assert config =~ "product: Mine.Product"
    refute config =~ "Test.Product"
    refute config =~ "ash_domains: [Lagrange.Billing]"

    assert_unchanged(igniter, "lib/test/repo.ex")
    assert_creates(igniter, "lib/test/summarize.ex")
    assert source(igniter, ".formatter.exs") =~ ":ash_postgres"
  end

  @tag subject: "Mix.Tasks.LagrangeKernel.Install/a-release-without-a-step-gets-a-notice"
  test "a release without the kernel's steps is named in a notice and left as it is" do
    mix =
      String.replace(
        @existing,
        "deps: deps()]",
        "deps: deps(), releases: [test: [steps: [:assemble]]]]"
      )

    igniter =
      [files: %{"mix.exs" => mix}]
      |> test_project()
      |> Igniter.compose_task("lagrange_kernel.install", [])

    assert source(igniter, "mix.exs") =~ "releases: [test: [steps: [:assemble]]]"

    for step <- ~w(strip_seeds write_commit) do
      assert Enum.any?(
               igniter.notices,
               &(&1 =~ "without &Lagrange.Platform.Release.Steps.#{step}/1")
             )
    end
  end

  @tag subject: "Mix.Tasks.LagrangeKernel.Install/a-new-project-gets-the-release"
  test "a project with no release gets the kernel's release steps" do
    igniter = Igniter.compose_task(test_project(), "lagrange_kernel.install", [])
    mix = source(igniter, "mix.exs")

    assert mix =~ "applications: [test: :permanent]"
    assert mix =~ "&Lagrange.Platform.Release.Steps.strip_seeds/1"
    assert mix =~ "&Lagrange.Platform.Release.Steps.write_commit/1"
    assert igniter.notices == []
  end

  @tag subject: "Mix.Tasks.LagrangeKernel.Install/a-second-run-changes-nothing"
  test "a second run changes nothing" do
    [files: %{"mix.exs" => @existing, "config/runtime.exs" => "import Config\n"}]
    |> test_project()
    |> Igniter.compose_task("lagrange_kernel.install", [])
    |> apply_igniter!()
    |> Igniter.compose_task("lagrange_kernel.install", [])
    |> assert_unchanged()
  end

  @tag subject: "Mix.Tasks.LagrangePlatform.Install/runs-lagrange-kernel-install"
  test "lagrange_platform.install runs lagrange_kernel.install" do
    test_project()
    |> Igniter.compose_task("lagrange_platform.install", [])
    |> assert_creates("lib/test/product.ex")
  end

  defp source(igniter, path),
    do: igniter.rewrite |> Rewrite.source!(path) |> Rewrite.Source.get(:content)

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "platform/FR-089/the-starters-ceiling-is-the-count-of-its-config"
  test "the starter's connection ceiling is the framework keys its config sets", %{tmp_dir: dir} do
    files = Lagrange.Platform.Starter.files("my_product")

    for {path, contents} <- files,
        String.starts_with?(path, "config/") or path == "connection.ceiling" do
      target = Path.join(dir, path)
      File.mkdir_p!(Path.dirname(target))
      File.write!(target, contents)
    end

    packages =
      "../../../../*"
      |> Path.expand(__DIR__)
      |> Path.wildcard()
      |> Enum.filter(&File.exists?(Path.join(&1, "api.snapshot")))

    assert {:ok, report} = Gatehouse.Connection.verdict(dir, "connection.ceiling", packages)
    assert report =~ "at the ceiling"
  end

  @tag subject: "platform/FR-089/the-starter-gates-its-connection-on-prepush"
  test "the starter runs the connection step on prepush and declares its contexts inline" do
    {config, _binding} = Code.eval_string(file_contents(".gatehouse.exs"))

    assert :connection in config[:gates][:prepush]
    refute :connection in config[:gates][:precommit]
    assert {"Notes", [exports: []]} in config[:graph][:contexts]

    igniter = Igniter.compose_task(test_project(), "lagrange_kernel.install", [])
    assert_creates(igniter, ".gatehouse.exs", file_contents(".gatehouse.exs"))
    assert_creates(igniter, "connection.ceiling", file_contents("connection.ceiling"))

    assert source(igniter, "mix.exs") =~ ~s(precommit: ["gatehouse.run precommit"])
    assert source(igniter, "mix.exs") =~ "{:gatehouse,"
  end

  @tag subject: "platform/FR-065/the-getting-started-guide-lists-the-installers-files"
  test "the getting-started guide lists exactly the files the installer writes" do
    guide = File.read!(Path.expand("../../../documentation/getting-started.md", __DIR__))
    listed = for [_, path] <- Regex.scan(~r/^\| `([^`]+)` \|/m, guide), do: path

    assert Enum.sort(listed) == Enum.sort(Map.keys(Lagrange.Platform.Starter.files("my_product")))
  end

  defp file_contents(path),
    do: Map.fetch!(Lagrange.Platform.Starter.files("test"), path)
end
