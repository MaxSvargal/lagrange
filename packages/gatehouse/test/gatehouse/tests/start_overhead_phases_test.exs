defmodule Gatehouse.Tests.StartOverheadPhasesTest do
  @moduledoc "`testing/FR-1564`: a test item's start overhead is recorded in phases."
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.{StartOverhead, Store}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp log(dir, name, body) do
    path = Path.join(dir, "#{name}.log")

    File.write!(
      path,
      body <> "Finished in 20.0 seconds (1.0s async, 19.0s sync)\n3 tests, 0 failures\n"
    )

    path
  end

  @tag scenario: "testing/FR-1564/S1"
  test "S1: a kit lane records four phases", %{tmp_dir: tmp} do
    store = Path.join(tmp, "store/x-passes")

    path =
      log(tmp, "kit", """
      lagrange_test_kit phase helper 4000
      Compiling 3 files (.ex)
      lagrange_test_kit phase database 31000
      lagrange_test_kit phase ready 38000
      """)

    lines =
      StartOverhead.finish(store, [%{name: "kit", dir: "apps/kit", wall_ms: 60_000, log: path}])

    phases = StartOverhead.phases(path, 40_000)

    assert phases == [start: 4000, database: 27_000, helper: 7000, load: 2000]
    assert abs(Enum.sum(Keyword.values(phases)) - 40_000) <= 1000

    assert Store.durations(store, :boot) == %{"apps/kit" => 40_000}

    assert Store.durations(store, :boot_phase) == %{
             "apps/kit start" => 4000,
             "apps/kit database" => 27_000,
             "apps/kit helper" => 7000,
             "apps/kit load" => 2000
           }

    assert "  kit: start overhead 40.0 s (start 4.0, database 27.0, helper 7.0, load 2.0)" in lines

    assert List.last(lines) ==
             "  start overhead by phase: start 4.0 s, database 27.0 s, helper 7.0 s, load 2.0 s"
  end

  @tag scenario: "testing/FR-1564/S2"
  test "S2: a lane without marks records one phase", %{tmp_dir: tmp} do
    store = Path.join(tmp, "store/x-passes")
    path = log(tmp, "plain", "Compiling 3 files (.ex)\n")

    lines =
      StartOverhead.finish(store, [%{name: "plain", dir: "apps/p", wall_ms: 25_000, log: path}])

    assert StartOverhead.phases(path, 5000) == [unsplit: 5000]
    assert Store.durations(store, :boot_phase) == %{"apps/p unsplit" => 5000}
    assert "  plain: start overhead 5.0 s" in lines
    assert List.last(lines) == "  start overhead by phase: unsplit 5.0 s"
  end
end
