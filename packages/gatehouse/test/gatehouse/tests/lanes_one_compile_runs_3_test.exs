defmodule Gatehouse.Tests.LanesOneCompileRuns3Test do
  @moduledoc """
  `testing/FR-1229/S3`, runs 11 to 15 of 20: the shards of one directory share
  one compile. The 20 runs are split over four modules that run side by
  side (`testing/FR-1338`).
  """
  # protects: no shard of a lane directory writes the consolidated protocols another shard reads
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.OneCompileFixture, as: Fixture

  @moduletag timeout: 600_000
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @runs 11..15

  @tag subject: "testing/FR-1229/S3/runs-11-to-15"
  test "the shards of one directory share one compile, runs 11 to 15", %{tmp_dir: root} do
    assert [_ | _] = Fixture.runs(Fixture.project!(root), @runs, "r3-")
  end
end
