defmodule Gatehouse.Tests.LanesOneCompileRuns4Test do
  @moduledoc """
  `testing/FR-1229/S3`, runs 16 to 20 of 20: the shards of one directory share
  one compile. The 20 runs are split over four modules that run side by
  side (`testing/FR-1338`).
  """
  # protects: no shard of a lane directory writes the consolidated protocols another shard reads
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.OneCompileFixture, as: Fixture

  @moduletag timeout: 600_000
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @runs 16..20

  @tag subject: "testing/FR-1229/S3/runs-16-to-20"
  test "the shards of one directory share one compile, runs 16 to 20", %{tmp_dir: root} do
    assert [_ | _] = Fixture.runs(Fixture.project!(root), @runs, "r4-")
  end
end
