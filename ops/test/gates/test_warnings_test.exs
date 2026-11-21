defmodule Ops.Gates.TestWarningsTest do
  @moduledoc "`testing/FR-1025`: the gate's test lanes compile test files with warnings as errors."
  # guards: a warning in a package's test file fails the gate lane that runs it
  use ExUnit.Case, async: true

  alias Gatehouse.Tests.Lanes

  # The repository's table, as far as running a lane goes: the args a lane adds.
  defmodule Table do
    @moduledoc false
    defdelegate compiled(dir), to: Ops.Lanes
  end

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  setup %{tmp_dir: root} do
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    %{root: root}
  end

  defp package(root, test_source, others \\ %{}) do
    dir = Path.join(root, "packages/fixture")
    File.mkdir_p!(Path.join(dir, "lib"))
    File.mkdir_p!(Path.join(dir, "test"))

    File.write!(Path.join(dir, "mix.exs"), """
    defmodule Fixture.MixProject do
      use Mix.Project
      def project, do: [app: :fixture, version: "0.0.0", deps: []]
    end
    """)

    File.write!(
      Path.join(dir, "lib/fixture.ex"),
      "defmodule Fixture do\n  def hi, do: :hi\nend\n"
    )

    File.write!(Path.join(dir, "test/test_helper.exs"), "ExUnit.start()\n")
    File.write!(Path.join(dir, "test/fixture_test.exs"), test_source)
    for {file, source} <- others, do: File.write!(Path.join(dir, file), source)
  end

  defp run(root) do
    lanes = [{"fixture", "packages/fixture", [], [{"MIX_ENV", "test"}]}]

    result =
      try do
        Lanes.run(lanes, nil, root: root, compile: false, table: Table)
      rescue
        error in Mix.Error -> {:raised, error.message}
      end

    {result, shell()}
  end

  defp shell(acc \\ "") do
    receive do
      {:mix_shell, _kind, [text]} -> shell(acc <> text <> "\n")
    after
      0 -> acc
    end
  end

  @tag subject: "testing/FR-1025/S1"
  test "testing/FR-1025/S1 an unused default in a test helper fails the lane, naming file and line",
       %{root: root} do
    package(root, """
    defmodule FixtureTest do
      use ExUnit.Case, async: true

      test "hi" do
        assert same?(Fixture.hi(), :hi)
      end

      defp same?(a, b \\\\ :hi), do: a == b
    end
    """)

    assert {{:raised, message}, output} = run(root)
    assert message =~ "the suite failed in: fixture"
    assert output =~ "default values for the optional arguments"
    assert output =~ "same?/2"
    assert output =~ "test/fixture_test.exs:8"
  end

  @tag subject: "testing/FR-1025/S1"
  test "a test that passes alone does not wash out a warning in another file",
       %{root: root} do
    package(
      root,
      """
      defmodule FixtureTest do
        use ExUnit.Case, async: true

        test "fails on its first run only" do
          marker = Path.expand("../first.marker", __DIR__)
          first? = not File.exists?(marker)
          File.write!(marker, "")
          refute first?
        end
      end
      """,
      %{
        "test/other_test.exs" => """
        defmodule OtherTest do
          use ExUnit.Case, async: true

          test "hi" do
            assert same?(Fixture.hi(), :hi)
          end

          defp same?(a, b \\\\ :hi), do: a == b
        end
        """
      }
    )

    assert {{:raised, message}, output} = run(root)
    assert message =~ "the suite failed in: fixture"
    refute output =~ "passes alone"
    refute output =~ "rerunning"
    [log] = Regex.run(~r/full log at (\S+)/, output, capture: :all_but_first)
    assert File.read!(log) =~ "test/other_test.exs:8"
  end

  @tag subject: "testing/FR-1025/S2"
  test "testing/FR-1025/S2 a suite that compiles clean passes on its tests alone", %{root: root} do
    package(root, """
    defmodule FixtureTest do
      use ExUnit.Case, async: true

      test "hi" do
        assert Fixture.hi() == :hi
      end
    end
    """)

    assert {:ok, output} = run(root)
    assert output =~ "fixture: Result: 1 passed" or output =~ "fixture: 1 test, 0 failures"
  end
end
