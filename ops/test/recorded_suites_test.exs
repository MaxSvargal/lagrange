defmodule Ops.RecordedSuitesTest do
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.{Affected, Closure}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 1_200_000
  @root Path.expand("../..", __DIR__)
  @dir "packages/lagrange_host"
  @test "packages/lagrange_host/test/ci_tools_test.exs"

  @tag scenario: "testing/FR-1040/S1"
  test "testing/FR-1040/S1 a plain lagrange_host file run under a run file records its key", %{
    tmp_dir: tmp
  } do
    store = Path.join(tmp, "lagrange-test-passes")
    graph = Closure.build(@root)
    %{run: run} = Affected.selection(graph, store, [@test])
    Ops.Lanes.seed_builds(@root, [@dir])

    {out, status} =
      System.cmd("mix", ["test", Path.relative_to(@test, @dir)],
        cd: Path.join(@root, @dir),
        env: [
          {"GATEHOUSE_TEST_PASSES", run},
          {"MIX_ENV", "test"},
          {"MIX_DEPS_PATH", Path.join(@root, "deps")},
          {"MIX_BUILD_PATH", nil},
          {"MIX_BUILD_ROOT", nil}
        ],
        stderr_to_stdout: true
      )

    assert status == 0, out
    assert [] == Closure.unpassed_in(graph, store, [@test])
  end
end
