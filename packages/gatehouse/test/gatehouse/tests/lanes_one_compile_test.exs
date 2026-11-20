defmodule Gatehouse.Tests.LanesOneCompileTest do
  @moduledoc """
  `testing/FR-1229`: the lanes of one directory share one compile. The 20
  stale-protocol runs of S3 are split over `lanes_one_compile_runs_*_test.exs`
  (`testing/FR-1338`); this module keeps S4.
  """
  # protects: no shard of a lane directory writes the consolidated protocols another shard reads
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.Lanes
  alias Gatehouse.Tests.OneCompileFixture, as: Fixture

  @moduletag timeout: 600_000
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: root}, do: %{root: Fixture.project!(root)}

  @tag scenario: "testing/FR-1229/S4"
  test "a directory that does not compile starts no shard", %{root: root} do
    File.write!(Path.join(root, "app/lib/broken.ex"), """
    defmodule App.Broken do
      def call, do: not_defined_here()
    end
    """)

    mark = Path.join(root, "marks/broken")
    File.mkdir_p!(Path.dirname(mark))

    error =
      assert_raise Mix.Error, fn ->
        Lanes.run(Fixture.shards(mark), nil, root: root, compile: false, alone_reruns: 0)
      end

    message = Exception.message(error)
    assert message =~ "no lane started"
    assert message =~ ~r/^app:$/m
    assert message =~ "not_defined_here"
    refute File.exists?(mark), "a shard of app started after its directory failed to compile"
  end
end
