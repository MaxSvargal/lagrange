defmodule LagrangeTestKit.ConfigFolderTest do
  # protects: deployment/FR-9361 - the configuration folder a test run makes for itself goes when its VM ends
  use ExUnit.Case, async: true

  alias KitTest.ChildSuite

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 240_000

  @probe """
  defmodule Fixture.ProbeTest do
    use ExUnit.Case

    test "the folder while the run lives" do
      dir = System.fetch_env!("XDG_CONFIG_HOME")
      IO.puts("probe dir=\#{dir}")
      IO.puts("probe made=\#{File.dir?(dir)}")
    end
  end
  """

  @tag scenario: "deployment/FR-9361/S2"
  test "a run's configuration folder is gone once its VM ends", %{tmp_dir: dir} do
    tmp = Path.join(dir, "tmp")
    File.mkdir_p!(tmp)

    {output, status} =
      ChildSuite.run(
        Path.join(dir, "app"),
        %{"test/test_helper.exs" => "LagrangeTestKit.start()\n", "test/probe_test.exs" => @probe},
        "",
        env: [{"TMPDIR", tmp}]
      )

    probes = ChildSuite.probes(output)
    assert status == 0, output
    assert String.starts_with?(probes["dir"], tmp <> "/lagrange-test-config-")
    assert probes["made"] == "true"
    refute File.exists?(probes["dir"])
  end
end
