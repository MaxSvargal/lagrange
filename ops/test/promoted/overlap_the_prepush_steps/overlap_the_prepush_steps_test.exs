defmodule Axonn.Promoted.OverlapThePrepushSteps.PrepushSnapshotTest do
  @moduledoc """
  Promoted out of the archived change overlap-the-prepush-steps.

  `testing/FR-073` -- prepush records passes under the tree it started on.
  """
  use ExUnit.Case, async: true

  @root Path.expand("../../../..", __DIR__)

  alias Gatehouse.Tests.Closure
  alias Gatehouse.Tests.{Affected, Store}

  @moduletag :tmp_dir

  @a "apps/axonn/test/a_test.exs"
  @c "apps/axonn/test/c_test.exs"

  @files %{
    "apps/axonn/lib/a.ex" => "defmodule Axonn.A do\n  def go, do: :ok\nend\n",
    "apps/axonn/lib/c.ex" => "defmodule Axonn.C do\n  def go, do: :ok\nend\n",
    @a => "defmodule Axonn.ATest do\n  use ExUnit.Case\n  test \"a\", do: Axonn.A.go()\nend\n",
    @c => "defmodule Axonn.CTest do\n  use ExUnit.Case\n  test \"c\", do: Axonn.C.go()\nend\n"
  }

  setup %{tmp_dir: dir} do
    root = Path.join(dir, "tree")

    for {path, text} <- @files do
      File.mkdir_p!(Path.dirname(Path.join(root, path)))
      File.write!(Path.join(root, path), text)
    end

    File.cp!(Path.join(@root, ".gatehouse.exs"), Path.join(root, ".gatehouse.exs"))

    %{root: root, store: Path.join(dir, "axonn-test-passes")}
  end

  defp snapshot(root, store), do: Affected.snapshot(root, store, ports: %{})

  describe "testing/FR-073/S1" do
    @describetag scenario: "testing/FR-073/S1"

    test "a file edited during prepush is named, and its pass is not recorded", ctx do
      started = System.os_time(:second)
      graph = snapshot(ctx.root, ctx.store)
      keys = Closure.keys_in(graph, [@a, @c])

      File.write!(Path.join(ctx.root, "apps/axonn/lib/a.ex"), "defmodule Axonn.A do\nend\n")

      Store.record(ctx.store, keys[@a])
      Store.record(ctx.store, keys[@c])

      assert Affected.moved(graph, ctx.store, started, ports: %{}) == [@a]
      refute Store.passed?(ctx.store, keys[@a])
      assert Store.passed?(ctx.store, keys[@c])
    end
  end

  describe "testing/FR-073/S2" do
    @describetag scenario: "testing/FR-073/S2"

    test "a file the repeat step recorded is not selected by the affected step", ctx do
      graph = snapshot(ctx.root, ctx.store)
      Store.record(ctx.store, Closure.keys_in(graph, [@a])[@a])

      File.write!(Path.join(ctx.root, "apps/axonn/lib/a.ex"), "defmodule Axonn.A do\nend\n")

      assert {:run, %{tests: tests}} =
               Affected.select(ctx.root, [], graph: graph, store: ctx.store)

      assert tests == [@c]
    end
  end
end

defmodule Axonn.Promoted.OverlapThePrepushSteps.TierOnceTest do
  @moduledoc """
  Promoted out of the archived change overlap-the-prepush-steps.

  `testing/FR-074` -- a test held by a tier's gate lane runs once per prepush.
  """
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.Affected

  @moduletag :tmp_dir

  @tiered "apps/axonn/test/registry_test.exs"
  @global "apps/axonn/test/global_test.exs"
  @plain "apps/axonn/test/plain_test.exs"

  @files %{
    @tiered =>
      "defmodule RegistryTest do\n  use ExUnit.Case\n  @moduletag :integration_reference\n  @moduletag :machine_global\n  test \"r\", do: :ok\nend\n",
    @global =>
      "defmodule GlobalTest do\n  use ExUnit.Case\n  @moduletag :machine_global\n  test \"g\", do: :ok\nend\n",
    @plain =>
      "defmodule PlainTest do\n  use ExUnit.Case, async: true\n  test \"p\", do: :ok\nend\n"
  }

  describe "testing/FR-074/S1" do
    @describetag scenario: "testing/FR-074/S1"

    test "a tier test is in its tier lane and in no plain or machine-global lane",
         %{tmp_dir: root} do
      for {path, text} <- @files do
        File.mkdir_p!(Path.dirname(Path.join(root, path)))
        File.write!(Path.join(root, path), text)
      end

      tests = Enum.sort(Map.keys(@files))

      lanes = [
        {"axonn", "apps/axonn", ["--exclude", "machine_global:true"], []},
        {"axonn-machine-global", "apps/axonn", ["--only", "machine_global:true"], []}
      ]

      held = Ops.TierLanes.held(root, tests)
      assert held == %{@tiered => :integration_reference}

      listed =
        Affected.lane_files(
          lanes,
          %{tests: tests, machine_global: MapSet.new([@tiered, @global])},
          held,
          "axonn-machine-global"
        )

      for {lane, files} <- listed do
        refute "test/registry_test.exs" in files, "#{lane} runs the tier-held file"
      end

      assert {"axonn-machine-global", ["test/global_test.exs"]} in listed

      assert {"tier-integration_reference", "apps/axonn", ["--only", "integration_reference"],
              _env} =
               List.keyfind(Ops.TierLanes.gate([]), :integration_reference, 0) |> elem(1)
    end
  end
end
