defmodule Gatehouse.Tests.LanesAloneTest do
  @moduledoc "`testing/FR-1006`: a failed test is rerun alone and called a bug or load."
  # protects: a lane never passes a test that fails alone, and never calls one flaky
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.Lanes

  @moduletag timeout: 300_000
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: root} do
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    # The default count, read here and not from this node's environment.
    %{root: root, reruns: Lanes.alone_reruns(nil)}
  end

  # An app whose test file `body` counts its runs in `runs.count` beside the app's `test`.
  defp app(root, name, body) do
    File.mkdir_p!(Path.join(root, "#{name}/test"))

    File.write!(Path.join(root, "#{name}/mix.exs"), """
    defmodule #{Macro.camelize(name)}.MixProject do
      use Mix.Project

      def project, do: [app: :#{name}, version: "0.1.0", elixir: "~> 1.17", deps: []]
    end
    """)

    File.write!(Path.join(root, "#{name}/test/test_helper.exs"), "ExUnit.start()\n")

    File.write!(Path.join(root, "#{name}/test/#{name}_test.exs"), """
    defmodule #{Macro.camelize(name)}.CountedTest do
      use ExUnit.Case, async: true

      defp run_number do
        counter = Path.expand("../runs.count", __DIR__)
        File.write!(counter, "run\\n", [:append])
        counter |> File.read!() |> String.split("\\n", trim: true) |> length()
      end

    #{body}
    end
    """)

    [{name, name, [], [{"MIX_ENV", "test"}]}]
  end

  defp runs(root, name) do
    root
    |> Path.join("#{name}/runs.count")
    |> File.read!()
    |> String.split("\n", trim: true)
    |> length()
  end

  defp shell_lines do
    receive do
      {:mix_shell, _kind, [line]} -> [line | shell_lines()]
    after
      0 -> []
    end
  end

  @tag subject: "testing/FR-1006/S1"
  test "testing/FR-1006/S1 a test that fails on its second rerun alone fails the lane", %{
    root: root,
    reruns: reruns
  } do
    lanes =
      app(root, "bug", """
        test "fails on its first and third run" do
          refute run_number() in [1, 3]
        end
      """)

    error =
      assert_raise Mix.Error, fn ->
        Lanes.run(lanes, nil, root: root, compile: false, alone_reruns: reruns)
      end

    assert error.message =~ "the suite failed in: bug"
    assert error.message =~ "fails alone: test/bug_test.exs:"
    assert runs(root, "bug") == 3

    lines = shell_lines()

    assert Enum.any?(
             lines,
             &(&1 =~ ~r/^  bug: fails alone on rerun 2 of 3: test\/bug_test.exs:\d+$/)
           )

    refute Enum.any?(lines, &(&1 =~ "flaky"))
  end

  @tag subject: "testing/FR-1006/S2"
  test "testing/FR-1006/S2 a test that passes all three reruns alone leaves the step warned", %{
    root: root,
    reruns: reruns
  } do
    lanes =
      app(root, "load", """
        test "fails on its first run only" do
          refute run_number() == 1
        end
      """)

    assert {:warned, detail} =
             Lanes.run(lanes, nil, root: root, compile: false, alone_reruns: reruns)

    assert detail =~ "passes alone: test/load_test.exs:"
    assert detail =~ "failed under load"
    assert runs(root, "load") == 4

    lines = shell_lines()

    assert Enum.any?(
             lines,
             &(&1 =~
                 ~r/^  load: passes alone 3 times, failed under load: test\/load_test.exs:\d+$/)
           )

    refute Enum.any?(lines, &(&1 =~ "flaky"))
    refute detail =~ "flaky"
  end

  @tag subject: "testing/FR-1006/S3"
  test "testing/FR-1006/S3 GATEHOUSE_ALONE_RERUNS sets the rerun count", %{root: root} do
    assert Lanes.alone_reruns(nil) == 3
    assert Lanes.alone_reruns("0") == 3
    assert Lanes.alone_reruns("many") == 3
    reruns = Lanes.alone_reruns("5")
    assert reruns == 5

    lanes =
      app(root, "count", """
        test "fails on its first run only" do
          refute run_number() == 1
        end
      """)

    assert {:warned, _detail} =
             Lanes.run(lanes, nil, root: root, compile: false, alone_reruns: reruns)

    assert runs(root, "count") == 1 + 5
  end

  @tag subject: "testing/FR-1006/S4"
  test "testing/FR-1006/S4 eleven failed tests are not rerun and fail the lane", %{
    root: root,
    reruns: reruns
  } do
    tests = for n <- 1..11, do: ~s|  test "fails #{n}", do: flunk("fails #{n}")\n|

    lanes =
      app(root, "many", """
        setup do
          run_number()
          :ok
        end

      #{Enum.join(tests)}
      """)

    assert_raise Mix.Error, ~r/the suite failed in: many/, fn ->
      Lanes.run(lanes, nil, root: root, compile: false, alone_reruns: reruns)
    end

    assert runs(root, "many") == 11
    refute Enum.any?(shell_lines(), &(&1 =~ "rerunning"))
  end

  @tag subject: "deployment/FR-1679/S1"
  test "deployment/FR-1679/S1 a failed test is not rerun alone once the rerun time is up", %{
    root: root,
    reruns: reruns
  } do
    assert Lanes.reruns_until(nil) == nil
    assert Lanes.reruns_until("") == nil
    assert Lanes.reruns_until("1700000000") == 1_700_000_000

    lanes =
      app(root, "late", """
        test "fails on its first run only" do
          refute run_number() == 1
        end
      """)

    error =
      assert_raise Mix.Error, fn ->
        Lanes.run(lanes, nil,
          root: root,
          compile: false,
          alone_reruns: reruns,
          reruns_until: System.os_time(:second) - 1
        )
      end

    assert error.message =~ "the suite failed in: late"
    assert runs(root, "late") == 1

    assert Enum.any?(
             shell_lines(),
             &(&1 =~ ~r/^  late: not rerun alone, the rerun time GATEHOUSE_RERUNS_UNTIL is up/)
           )
  end
end
