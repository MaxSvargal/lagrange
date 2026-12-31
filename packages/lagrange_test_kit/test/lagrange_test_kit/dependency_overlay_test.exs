# protects: testing/FR-056, a framework reader built as a product's dependency sees a test's values, or the kit refuses to start
defmodule LagrangeTestKit.DependencyOverlayTest do
  @moduledoc """
  `testing/FR-056/S6`: a fixture product, in a Mix project of its own, builds
  `lagrange_resource` as its dependency. The third-party builds are copied from this suite's.
  """
  use ExUnit.Case, async: true

  @moduletag slow: "builds a fixture product and runs its suite"
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 600_000

  @packages Path.expand("../../..", __DIR__)
  @root Path.dirname(@packages)
  @own ~w(lagrange_resource lagrange_test_kit lagrange_boundary gatehouse)

  @mix """
  defmodule OverlayProduct.MixProject do
    use Mix.Project

    def project,
      do: [
        app: :overlay_product,
        version: "0.1.0",
        deps_path: #{inspect(Path.join(@root, "deps"))},
        lockfile: #{inspect(Path.join(@root, "mix.lock"))},
        deps: [
          {:lagrange_resource, path: #{inspect(Path.join(@packages, "lagrange_resource"))}},
          {:lagrange_test_kit, path: #{inspect(Path.join(@packages, "lagrange_test_kit"))}}
        ]
      ]

    def application, do: [extra_applications: [:logger]]
  end
  """

  @overlay_test """
  defmodule OverlayProduct.OverlayTest do
    use LagrangeTestKit.DataCase

    test "a task the test started reads the test's value" do
      with_config(:overlay_product, greeting: "the test's")
      read = Task.async(fn -> Lagrange.Config.get_env(:overlay_product, :greeting, nil) end)
      assert Task.await(read) == "the test's"
    end
  end
  """

  defp suite(dir, switch) do
    files = %{
      "mix.exs" => @mix,
      "config/config.exs" => "import Config\nimport_config \"test.exs\"\n",
      "config/test.exs" =>
        "import Config\nconfig :overlay_product, greeting: \"the application's\"\n" <> switch,
      "test/test_helper.exs" => "ExUnit.start()\n",
      "test/overlay_test.exs" => @overlay_test
    }

    for {path, text} <- files do
      full = Path.join(dir, path)
      File.mkdir_p!(Path.dirname(full))
      File.write!(full, text)
    end

    build = Path.join(dir, "_build/test")
    File.mkdir_p!(Path.join(build, "lib"))
    built = Path.join(Mix.Project.build_path(), "lib")

    for app <- File.ls!(built),
        app not in @own,
        File.dir?(Path.join([@root, "deps", app])),
        do: {_, 0} = System.cmd("cp", ["-aL", Path.join(built, app), Path.join(build, "lib")])

    System.cmd("mix", ["test"],
      cd: dir,
      env:
        Gatehouse.Tests.ChildEnv.env([
          {"MIX_ENV", "test"},
          {"MIX_BUILD_PATH", build},
          {"MIX_BUILD_ROOT", nil},
          {"MIX_DEPS_PATH", Path.join(@root, "deps")}
        ]),
      stderr_to_stdout: true
    )
  end

  @tag scenario: "testing/FR-056/S6"
  test "with the switch on, a task reads the test's value", %{tmp_dir: dir} do
    {out, status} = suite(dir, "config :lagrange_resource, test_kit: true\n")
    assert status == 0, String.slice(out, -4000, 4000)
    assert out =~ "1 passed" or out =~ "1 test, 0 failures", out
  end

  @tag scenario: "testing/FR-056/S6"
  test "with the switch off, the first case names it", %{tmp_dir: dir} do
    {out, status} = suite(dir, "")
    assert status != 0
    assert out =~ "config :lagrange_resource, test_kit: true", String.slice(out, -4000, 4000)
  end
end
