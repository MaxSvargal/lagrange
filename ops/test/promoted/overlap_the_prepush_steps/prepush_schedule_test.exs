defmodule Axonn.Promoted.OverlapThePrepushSteps.PrepushScheduleTest do
  @moduledoc """
  Promoted out of the archived change overlap-the-prepush-steps.

  `testing/FR-072` -- prepush runs independent steps at the same time and reports as a serial run would.
  """
  use ExUnit.Case, async: true

  @root Path.expand("../../../..", __DIR__)

  import ExUnit.CaptureIO

  alias Gatehouse.Gates
  alias Gatehouse.Step
  alias Gatehouse.Tests.Affected

  defp second_long(name, test, result) do
    struct!(Step,
      name: name,
      after: [],
      fix: {:edit, "the test above"},
      run: fn _argv ->
        send(test, {:started, name, System.monotonic_time(:millisecond)})

        receive do
          :never -> :ok
        after
          1_000 -> :ok
        end

        send(test, {:finished, name, System.monotonic_time(:millisecond)})
        result.()
      end
    )
  end

  defp shell_errors(acc \\ "") do
    receive do
      {:mix_shell, :error, [message]} -> shell_errors(acc <> message <> "\n")
    after
      0 -> acc
    end
  end

  describe "testing/FR-072/S1" do
    @describetag scenario: "testing/FR-072/S1"

    test "two steps that read nothing of each other overlap" do
      test = self()
      started = System.monotonic_time(:millisecond)

      results =
        Gates.run([
          second_long("package_repeat", test, fn -> :ok end),
          second_long("product_repeat", test, fn -> :ok end)
        ])

      total = System.monotonic_time(:millisecond) - started

      assert_received {:started, "package_repeat", a_start}
      assert_received {:finished, "package_repeat", a_end}
      assert_received {:started, "product_repeat", b_start}
      assert_received {:finished, "product_repeat", b_end}

      assert a_start < b_end and b_start < a_end, "the two steps ran one after the other"
      assert total < Enum.sum(Enum.map(results, &round(&1.seconds * 1000)))

      assert Enum.map(results, &{&1.step.name, &1.status}) ==
               [{"package_repeat", :ok}, {"product_repeat", :ok}]
    end
  end

  describe "testing/FR-072/S2" do
    @describetag scenario: "testing/FR-072/S2"

    test "both failures of two concurrent steps are reported, and the run fails" do
      test = self()

      {{results, errors}, output} =
        with_io(fn ->
          with_io(:stderr, fn ->
            Gates.run([
              second_long("package_repeat", test, fn -> Mix.raise("package seed 7 differs") end),
              second_long("product_repeat", test, fn -> Mix.raise("product seed 9 differs") end)
            ])
          end)
        end)

      assert Enum.map(results, & &1.status) == [:failed, :failed]

      error = assert_raise Mix.Error, fn -> Gates.report("prepush", results) end
      assert error.message =~ "2 failed"
      assert error.message =~ "package_repeat"
      assert error.message =~ "product_repeat"

      printed = output <> errors <> shell_errors()
      assert printed =~ "package seed 7 differs"
      assert printed =~ "product seed 9 differs"
    end
  end

  describe "testing/FR-072/S3" do
    @describetag scenario: "testing/FR-072/S3"
    @describetag :tmp_dir

    test "the repeat step's files and the affected step's files are disjoint", %{tmp_dir: root} do
      files = %{
        "apps/axonn/test/plain_test.exs" =>
          "defmodule PlainTest do\n  use ExUnit.Case, async: true\n  test \"p\", do: :ok\nend\n",
        "apps/axonn/test/global_test.exs" =>
          "defmodule GlobalTest do\n  use ExUnit.Case\n  @moduletag :machine_global\n  test \"g\", do: :ok\nend\n",
        "apps/axonn_web/test/web_test.exs" =>
          "defmodule WebTest do\n  use ExUnit.Case, async: true\n  test \"w\", do: :ok\nend\n",
        "packages/lagrange_engine/test/engine_test.exs" =>
          "defmodule EngineTest do\n  use ExUnit.Case, async: true\n  test \"e\", do: :ok\nend\n",
        "packages/lagrange_test_kit/test/kit_test.exs" =>
          "defmodule KitTest do\n  use ExUnit.Case, async: true\n  test \"k\", do: :ok\nend\n"
      }

      for {path, text} <- files do
        File.mkdir_p!(Path.dirname(Path.join(root, path)))
        File.write!(Path.join(root, path), text)
      end

      File.cp!(Path.join(@root, ".gatehouse.exs"), Path.join(root, ".gatehouse.exs"))

      graph = Gatehouse.Tests.Closure.build(root, ports: %{})
      tests = Enum.sort(Map.keys(files))

      repeat = Affected.part(graph, tests, :product)
      platform = Affected.part(graph, tests, :platform)

      assert MapSet.disjoint?(MapSet.new(repeat), MapSet.new(platform))
      assert Enum.sort(repeat ++ platform) == tests
      assert "apps/axonn/test/plain_test.exs" in repeat
      assert "apps/axonn/test/global_test.exs" in platform
      assert "packages/lagrange_engine/test/engine_test.exs" in platform
    end
  end
end
