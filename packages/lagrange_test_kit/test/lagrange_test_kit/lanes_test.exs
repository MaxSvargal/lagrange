defmodule LagrangeTestKit.LanesTest do
  use ExUnit.Case, async: false

  alias Gatehouse.Config

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tiers """
  defmodule LanesFixture.Tiers do
    def entries do
      [
        [
          tag: :browser,
          needs: "a browser",
          runs_in: "its own lane",
          lane: {:gate, [""]},
          inputs: :all
        ]
      ]
    end
  end
  """

  defp fixture(dir) do
    File.mkdir_p!(Path.join(dir, "test"))
    File.write!(Path.join(dir, ".gatehouse.exs"), "[tests: [tiers: \"test/tiers.exs\"]]\n")
    File.write!(Path.join(dir, "test/test_helper.exs"), "ExUnit.start()\n")
    File.write!(Path.join(dir, "test/tiers.exs"), @tiers)
    dir
  end

  defp printed(dir) do
    Mix.shell(Mix.Shell.Process)

    Config.with_override(:root, dir, fn ->
      Gatehouse.Tests.Lanes.main(["--dry-run"], root: dir, table: LagrangeTestKit.Lanes)
    end)

    lines(Mix.Shell.Process)
  after
    Mix.shell(Mix.Shell.IO)
  end

  defp lines(_shell) do
    receive do
      {:mix_shell, :info, [line]} -> [line | lines(nil)]
    after
      0 -> []
    end
  end

  @tag scenario: "testing/FR-1135/S1"
  test "a product tier from the configured tier file becomes its own lane, sized by the budget",
       %{tmp_dir: dir} do
    lines = printed(fixture(dir))

    assert Enum.any?(lines, &String.starts_with?(&1, "tier-browser: mix test --only browser")),
           Enum.join(lines, "\n")

    assert Enum.any?(lines, &(&1 =~ ~r/\Atest(-\d+of\d+)?: mix test --exclude browser/))
    refute function_exported?(LagrangeTestKit.Lanes, :at_once, 0)
    refute function_exported?(LagrangeTestKit.Lanes, :partitions, 0)

    assert LagrangeTestKit.Tiers.file(dir) == Path.join(dir, "test/tiers.exs")
    assert :browser in Enum.map(LagrangeTestKit.Tiers.all(dir), & &1.tag)
  end

  test "without tests: [tiers:] the tier file is ops/tiers.exs", %{tmp_dir: dir} do
    File.write!(Path.join(dir, ".gatehouse.exs"), "[]\n")
    assert LagrangeTestKit.Tiers.file(dir) == Path.join(dir, "ops/tiers.exs")
    refute :browser in Enum.map(LagrangeTestKit.Tiers.all(dir), & &1.tag)
  end

  # guards: a package whose derived suites the kit mounts gets no mount-on lane in an affected run.
  @tag subject: "LagrangeTestKit.Lanes/an-app-that-mounts-derived-suites-names-its-mounted-args"
  test "an app that starts the kit and names domains has mounted args; derived: false has none",
       %{tmp_dir: dir} do
    File.mkdir_p!(Path.join(dir, "test"))
    File.mkdir_p!(Path.join(dir, "config"))
    File.write!(Path.join(dir, "test/test_helper.exs"), "LagrangeTestKit.start_platform()\n")
    File.write!(Path.join(dir, "mix.exs"), "[ash_domains: [App.Domain]]\n")

    assert LagrangeTestKit.Lanes.mounted_args(dir) ==
             ["--exclude", "test", "--include", "derived"]

    File.write!(
      Path.join(dir, "config/test.exs"),
      "# derived: false is said below\nderived: false\n"
    )

    assert LagrangeTestKit.Lanes.mounted_args(dir) == nil

    File.write!(Path.join(dir, "config/test.exs"), "# derived: false\n")
    File.write!(Path.join(dir, "test/test_helper.exs"), "ExUnit.start()\n")
    assert LagrangeTestKit.Lanes.mounted_args(dir) == nil
  end
end
