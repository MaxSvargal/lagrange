defmodule Axonn.Promoted.StopFalseGreensAndRedsInTheGates.CountMergeTest do
  @moduledoc """
  Promoted out of the archived change stop-false-greens-and-reds-in-the-gates.

  `verification/FR-050/S4` -- a count changed on both sides merges as
  ours + theirs - base; `wall` keeps the lower value.
  """
  use ExUnit.Case, async: true

  alias Gatehouse.Bookkeeping

  @tests "apps/axonn/test.ceiling"
  @surface "apps/axonn_web/studio-surface.ceiling"

  @base """
  # axonn's test tree.
  hand_written 583
  sync 40
  wall 900
  """

  @tag scenario: "verification/FR-050/S4"
  test "verification/FR-050/S4: hand_written 582 and 584 from 583 merge to 583, wall to the lower" do
    ours =
      String.replace(@base, ["hand_written 583", "wall 900"], fn
        "hand_written 583" -> "hand_written 582"
        "wall 900" -> "wall 880"
      end)

    theirs =
      String.replace(@base, ["hand_written 583", "wall 900"], fn
        "hand_written 583" -> "hand_written 584"
        "wall 900" -> "wall 890"
      end)

    assert {:ok, text} = Bookkeeping.merge(@tests, @base, ours, theirs)
    assert text =~ ~r/^hand_written 583$/m
    assert text =~ ~r/^wall 880$/m
    assert text =~ ~r/^sync 40$/m
  end

  @tag scenario: "verification/FR-050/S4"

  @tag subject: "verification/FR-050/S4/two-raises-one-count-add-scalar"
  test "verification/FR-050/S4: two raises of one count add, and a scalar ceiling adds too" do
    ours = String.replace(@base, "sync 40", "sync 42")
    theirs = String.replace(@base, "sync 40", "sync 45  # change: grow-a")

    assert {:ok, text} = Bookkeeping.merge(@tests, @base, ours, theirs)
    assert text =~ ~r/^sync 47  # change: grow-a$/m

    assert {:ok, "13\n"} =
             Bookkeeping.merge("apps/axonn/max_runs.ceiling", "10\n", "11\n", "12\n")

    assert {:ok, "0\n"} = Bookkeeping.merge("apps/axonn/max_runs.ceiling", "10\n", "4\n", "3\n")
  end

  @tag scenario: "verification/FR-050/S4"

  @tag subject: "verification/FR-050/S4/per-file-ceiling-keeps-lower-value"
  test "verification/FR-050/S4: a per-file ceiling keeps the lower value" do
    base = "lib/a.ex 400 70 0 0\n"

    assert {:ok, "lib/a.ex 380 70 0 0\n"} =
             Bookkeeping.merge(@surface, base, "lib/a.ex 380 70 0 0\n", "lib/a.ex 420 70 0 0\n")
  end
end

defmodule Axonn.Promoted.StopFalseGreensAndRedsInTheGates.RepeatLoadTest do
  @moduledoc """
  Promoted out of the archived change stop-false-greens-and-reds-in-the-gates.

  `testing/FR-079/S3` -- a test that passes alone is reported as load-sensitive.
  `testing/FR-079/S4` -- a test that fails alone is reported with its seed.

  Each test hands `Gatehouse.Tests.SuiteChecks.settle/3` the seeded results of a
  fixture package, so the solo rerun is real and the seeds are fixed.
  """
  use ExUnit.Case, async: true

  @moduletag timeout: 180_000

  @compile {:no_warn_undefined, [{Ops.PackageTests, :settle, 2}]}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: dir} do
    File.mkdir_p!(Path.join(dir, "test"))

    File.write!(Path.join(dir, "mix.exs"), """
    defmodule RepeatFixture.MixProject do
      use Mix.Project
      def project, do: [app: :repeat_fixture, version: "0.1.0"]
    end
    """)

    File.write!(Path.join(dir, "test/test_helper.exs"), "ExUnit.start()\n")
    {:ok, dir: dir}
  end

  @tag scenario: "testing/FR-079/S3"
  test "testing/FR-079/S3: a test that fails only beside another file is load-sensitive",
       %{dir: dir} do
    File.write!(Path.join(dir, "test/tight_test.exs"), """
    defmodule RepeatFixture.TightTest do
      use ExUnit.Case

      test "finishes before its neighbour loads" do
        refute Code.ensure_loaded?(RepeatFixture.NeighbourTest), "the neighbour was loaded"
      end
    end
    """)

    File.write!(Path.join(dir, "test/neighbour_test.exs"), """
    defmodule RepeatFixture.NeighbourTest do
      use ExUnit.Case
      test "is here", do: assert(true)
    end
    """)

    name = "test finishes before its neighbour loads (RepeatFixture.TightTest)"
    failure = %{test: name, file: "test/tight_test.exs", detail: "    the neighbour was loaded"}
    results = [{101, [failure]}, {202, []}, {303, []}]

    assert %{seeded: [], load: [load]} = Gatehouse.Tests.SuiteChecks.settle(dir, results)
    assert load.test == name
    assert load.seed == 101
    assert load.file == "test/tight_test.exs"

    assert Gatehouse.Tests.SuiteChecks.load_line(load) ==
             "load-sensitive: #{name} under --seed 101: the neighbour was loaded"
  end

  @tag scenario: "testing/FR-079/S4"
  test "testing/FR-079/S4: a test that fails alone under its seed is reported with the seed",
       %{dir: dir} do
    File.write!(Path.join(dir, "test/order_test.exs"), """
    defmodule RepeatFixture.OrderTest do
      use ExUnit.Case

      test "holds under an even seed" do
        assert rem(ExUnit.configuration()[:seed], 2) == 0, "odd seed"
      end
    end
    """)

    name = "test holds under an even seed (RepeatFixture.OrderTest)"
    failure = %{test: name, file: "test/order_test.exs", detail: "    odd seed"}
    results = [{101, [failure]}, {202, []}, {304, []}]

    assert %{seeded: [seeded], load: []} = Gatehouse.Tests.SuiteChecks.settle(dir, results)
    assert %{test: ^name, seed: 101, file: "test/order_test.exs"} = seeded
  end
end
