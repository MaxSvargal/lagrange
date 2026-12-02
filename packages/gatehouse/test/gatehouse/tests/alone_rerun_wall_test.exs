defmodule Gatehouse.Tests.AloneRerunWallTest do
  @moduledoc "`testing/FR-1572`: the alone reruns run under their own budget and name themselves while pending."
  # protects: a wall during alone reruns is told from a red, and a test that fails alone stays red
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.Lanes

  @moduletag timeout: 300_000
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: root} do
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    progress = Path.join(root, "progress")
    File.mkdir_p!(progress)
    %{root: root, progress: progress, reruns: Lanes.alone_reruns(nil)}
  end

  # An app `name` with one test file per entry of `bodies`, each counting its runs in
  # `FILE.count` beside the app's `test`; `seen/0` copies the lane's pending alone reruns
  # into `seen` under the app.
  defp app(root, progress, name, bodies) do
    File.mkdir_p!(Path.join(root, "#{name}/test"))

    File.write!(Path.join(root, "#{name}/mix.exs"), """
    defmodule #{Macro.camelize(name)}.MixProject do
      use Mix.Project

      def project, do: [app: :#{name}, version: "0.1.0", elixir: "~> 1.17", deps: []]
    end
    """)

    File.write!(Path.join(root, "#{name}/test/test_helper.exs"), "ExUnit.start()\n")

    for {file, body} <- bodies do
      File.write!(Path.join(root, "#{name}/test/#{file}_test.exs"), """
      defmodule #{Macro.camelize(name)}.#{Macro.camelize(file)}Test do
        use ExUnit.Case, async: true

        defp run_number do
          counter = Path.expand("../#{file}.count", __DIR__)
          File.write!(counter, "run\\n", [:append])
          counter |> File.read!() |> String.split("\\n", trim: true) |> length()
        end

        defp seen do
          mark = #{inspect(Path.join(progress, "alone-#{name}"))}
          if File.exists?(mark), do: File.cp!(mark, Path.expand("../seen", __DIR__))
        end

      #{body}
      end
      """)
    end

    [{name, name, [], [{"MIX_ENV", "test"}]}]
  end

  defp shell_lines do
    receive do
      {:mix_shell, _kind, [line]} -> [line | shell_lines()]
    after
      0 -> []
    end
  end

  describe "testing/FR-1572/S1" do
    @describetag scenario: "testing/FR-1572/S1"

    test "a wall during alone reruns is an overload", %{
      root: root,
      progress: progress,
      reruns: reruns
    } do
      body = """
        test "fails on its first run only" do
          seen()
          refute run_number() == 1
        end
      """

      lanes = app(root, progress, "wall", [{"a", body}, {"b", body}])

      assert {:warned, _detail} =
               Lanes.run(lanes, nil,
                 root: root,
                 compile: false,
                 alone_reruns: reruns,
                 progress_dir: progress
               )

      pending = File.read!(Path.join(root, "wall/seen"))
      assert pending =~ ~r{^test/a_test\.exs:\d+$}m, pending
      assert pending =~ ~r{^test/b_test\.exs:\d+$}m, pending
      assert File.ls!(progress) == []
    end

    test "the alone budget runs from the reruns' start and never past the run's rerun time" do
      assert Lanes.alone_wall(nil) == 900
      assert Lanes.alone_wall("0") == 900
      assert Lanes.alone_wall("soon") == 900
      assert Lanes.alone_wall("60") == 60

      now = System.os_time(:second)
      assert Lanes.alone_until(nil, 900) in (now + 900)..(now + 902)
      assert Lanes.alone_until(now + 100, 900) == now + 100
      assert Lanes.alone_until(now + 5000, 900) in (now + 900)..(now + 902)
    end
  end

  describe "testing/FR-1572/S2" do
    @describetag scenario: "testing/FR-1572/S2"

    test "a test that fails alone is still red", %{
      root: root,
      progress: progress,
      reruns: reruns
    } do
      lanes =
        app(root, progress, "red", [
          {"bug",
           """
             test "fails on every run" do
               seen()
               assert run_number() == 0
             end
           """}
        ])

      error =
        assert_raise Mix.Error, fn ->
          Lanes.run(lanes, nil,
            root: root,
            compile: false,
            alone_reruns: reruns,
            alone_wall: 900,
            progress_dir: progress
          )
        end

      assert error.message =~ "the suite failed in: red"
      assert error.message =~ "fails alone: test/bug_test.exs:"

      lines = shell_lines()

      assert Enum.any?(
               lines,
               &(&1 =~ ~r/^  red: fails alone on rerun 1 of 3: test\/bug_test.exs:\d+$/)
             )

      refute Enum.any?(lines, &(&1 =~ "not rerun alone"))
      refute error.message =~ "overload"
      assert File.read!(Path.join(root, "red/seen")) =~ "test/bug_test.exs:"
      assert File.ls!(progress) == []
    end
  end
end
