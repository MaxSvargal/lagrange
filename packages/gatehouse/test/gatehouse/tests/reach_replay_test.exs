defmodule Gatehouse.Tests.ReachReplayTest do
  @moduledoc """
  `testing/FR-1298/S1` -- a replay where every failing test file is in the node selection reports no miss.
  `testing/FR-1298/S2` -- a replay names the function and the test file the node selection missed.
  """
  # protects: testing/FR-1298
  # guards: Mix.Tasks.Gatehouse.Reach.Replay
  # Sync: the root is an override every reader shares.
  use ExUnit.Case, async: false

  alias Gatehouse.Config
  alias Mix.Tasks.Gatehouse.Reach.Replay

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @settings """
  [
    tests: [
      sources: ["lib/**/*.ex"],
      tests: ["test/**/*_test.exs"],
      globals: ["mix.exs"],
      store: "fx-test-passes"
    ]
  ]
  """

  @mix """
  defmodule Fx.MixProject do
    use Mix.Project

    def project, do: [app: :fx, version: "0.1.0", deps: []]
  end
  """

  @a """
  defmodule Fx.A do
    def f, do: Fx.B.h()

    def g(:x), do: :ok
    def g(_), do: :ok
  end
  """

  @b """
  defmodule Fx.B do
    def h, do: :ok
  end
  """

  setup %{tmp_dir: root} do
    Config.put_override(:root, root)
    on_exit(fn -> Config.delete_override(:root) end)
  end

  defp project!(root, tests) do
    files =
      Map.merge(
        %{
          ".gatehouse.exs" => @settings,
          "mix.exs" => @mix,
          "lib/fx/a.ex" => @a,
          "lib/fx/b.ex" => @b,
          "test/test_helper.exs" => "ExUnit.start()\n"
        },
        tests
      )

    for {path, body} <- files do
      full = Path.join(root, path)
      File.mkdir_p!(Path.dirname(full))
      File.write!(full, body)
    end

    # Its own repository, so the scan cache stays under the fixture.
    Gatehouse.GitFixture.repo!(root, %{})

    Map.new(files, fn {path, _} -> {path, File.read!(Path.join(root, path))} end)
  end

  defp unchanged?(root, before),
    do: Enum.all?(before, fn {path, body} -> File.read!(Path.join(root, path)) == body end)

  defp test_file(name, body) do
    """
    defmodule Fx.#{name}Test do
      use ExUnit.Case
    #{body}
    end
    """
  end

  @tag scenario: "testing/FR-1298/S1"
  test "a replay where every failing test file is selected", %{tmp_dir: root} do
    before =
      project!(root, %{
        "test/fx/a_test.exs" => test_file("A", ~s|  test "f", do: assert(Fx.A.f() == :ok)|),
        "test/fx/c_test.exs" => test_file("C", ~s|  test "g", do: assert(Fx.A.g(:y) == :ok)|)
      })

    Replay.run(["--count", "3", "--seed", "1"])

    assert_received {:mix_shell, :info, ["gatehouse.reach.replay: 3 function(s), 0 miss(es)"]}
    assert unchanged?(root, before)
  end

  @tag scenario: "testing/FR-1298/S2"
  test "a replay that finds a miss", %{tmp_dir: root} do
    built = """
      test "g through a built name" do
        name = "A"
        assert Module.concat(Fx, name).g(:y) == :ok
      end

      test "f", do: assert(Fx.A.f() == :ok)
    """

    before =
      project!(root, %{
        "test/fx/a_test.exs" => test_file("A", built),
        "test/fx/c_test.exs" => test_file("C", ~s|  test "g", do: assert(Fx.A.g(:y) == :ok)|)
      })

    assert_raise Mix.Error, ~r/1 miss\(es\)/, fn ->
      Replay.run(["--count", "5", "--seed", "1"])
    end

    assert_received {:mix_shell, :error,
                     ["  miss: lib/fx/a.ex: Fx.A.g  failed test/fx/a_test.exs, not selected"]}

    assert unchanged?(root, before)
  end
end
