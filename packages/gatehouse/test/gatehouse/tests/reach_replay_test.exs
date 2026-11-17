defmodule Gatehouse.Tests.ReachReplayTest do
  @moduledoc """
  `testing/FR-1298/S1` -- a replay where every failing test file is in the node selection reports no miss.
  `testing/FR-1298/S2` -- a replay names the function and the test file the node selection missed.
  `testing/FR-1298/S5` -- an unselected failure that passes its second run under the same fault is named as not repeated, not a miss.
  The time limit of each run: a fault that hangs only selected test files is
  no miss once its unselected ones pass alone; one that hangs an unselected
  test file fails the replay.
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

  defp project!(root, tests, settings \\ @settings) do
    files =
      Map.merge(
        %{
          ".gatehouse.exs" => settings,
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

  # A change to a global file selects every test file (`testing/FR-003`),
  # so a fault there is no miss even where no test file's reach holds it.
  test "a fault in a global file is no miss", %{tmp_dir: root} do
    settings =
      String.replace(@settings, ~s|globals: ["mix.exs"]|, ~s|globals: ["mix.exs", "lib/fx/g.ex"]|)

    built = """
      test "k through a built name" do
        name = "G"
        assert Module.concat(Fx, name).k() == :ok
      end
    """

    before =
      project!(
        root,
        %{
          "lib/fx/g.ex" => "defmodule Fx.G do\n  def k, do: :ok\nend\n",
          "test/fx/a_test.exs" => test_file("A", built),
          "test/fx/c_test.exs" => test_file("C", ~s|  test "k", do: assert(Fx.G.k() == :ok)|)
        },
        settings
      )

    Replay.run(["--count", "1", "--seed", "1"])

    assert_received {:mix_shell, :info, ["  lib/fx/g.ex: Fx.G.k - 2 run, 2 selected, 2 failed"]}
    assert_received {:mix_shell, :info, ["gatehouse.reach.replay: 1 function(s), 0 miss(es)"]}
    assert unchanged?(root, before)
  end

  # A test that rescues the fault and waits forever: the run ends only by
  # the time limit. A real run of it waits out that limit, so a hang test
  # puts `stand_in/2` in place of the `mix test` child.
  defp hang(call),
    do: """
      test "hangs on a fault" do
        try do
          #{call}
        rescue
          _ -> receive(do: (:never_sent -> :ok))
        end
      end
    """

  # The `mix test` child of a replay without its clock: what a run of the
  # test files does is read off `outcomes`, each file's `{outcome,
  # functions}` in order, the first whose function holds the fault now
  # deciding, so a hang answers as its time limit passing at once. The
  # outcomes are the ones the fixture's own test files give in a real run.
  # A test file in `once` gives its outcome on its first run under a fault
  # and passes every later run under that fault, as a failure from load does.
  defp stand_in(root, outcomes, once \\ []) do
    {:ok, seen} = Agent.start_link(fn -> MapSet.new() end)

    Config.put_override(:mix_test, fn _root, _app, tests, _env, _timeout ->
      faulted = faulted(root)

      results =
        for test <- tests,
            do:
              {test, outcome(outcomes[test] || [], faulted, test in once, {test, faulted}, seen)}

      failed = for {test, :fail} <- results, do: "     #{test}:1\n"

      cond do
        Enum.any?(results, &(elem(&1, 1) == :hang)) -> {:timeout, ""}
        failed == [] -> {:exit, 0, ""}
        true -> {:exit, 2, Enum.join(failed)}
      end
    end)

    on_exit(fn -> Config.delete_override(:mix_test) end)
  end

  defp outcome(outcomes, faulted, once?, key, seen) do
    outcome =
      Enum.find_value(outcomes, :pass, fn {outcome, funs} ->
        if Enum.any?(funs, &(&1 in faulted)), do: outcome
      end)

    cond do
      outcome == :pass or not once? -> outcome
      Agent.get_and_update(seen, &{key in &1, MapSet.put(&1, key)}) -> :pass
      true -> outcome
    end
  end

  # The functions the replay's fault raises in, as it wrote them on disk.
  defp faulted(root) do
    for file <- Path.wildcard(Path.join(root, "lib/**/*.ex")),
        [_, name] <-
          Regex.scan(
            ~r/^\s*defp?\s+(\w+)[^\n]*\bdo\n\s*raise "gatehouse.reach.replay: injected fault"/m,
            File.read!(file)
          ),
        uniq: true,
        do: name
  end

  @tag scenario: "testing/FR-1298/S5"
  test "a failure that does not repeat", %{tmp_dir: root} do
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

    stand_in(
      root,
      %{
        "test/fx/a_test.exs" => [fail: ["g", "f", "h"]],
        "test/fx/c_test.exs" => [fail: ["g"]]
      },
      ["test/fx/a_test.exs"]
    )

    Replay.run(["--count", "5", "--seed", "1"])

    assert_received {:mix_shell, :info,
                     [
                       "  not repeated: lib/fx/a.ex: Fx.A.g  failed test/fx/a_test.exs, " <>
                         "not selected, passed when run again"
                     ]}

    assert_received {:mix_shell, :info, ["gatehouse.reach.replay: " <> summary]}
    assert summary =~ ", 0 miss(es)"
    assert unchanged?(root, before)
  end

  test "a fault that hangs only selected tests is not a miss", %{tmp_dir: root} do
    before =
      project!(root, %{
        "test/fx/a_test.exs" => test_file("A", hang("Fx.A.f()")),
        "test/fx/c_test.exs" => test_file("C", ~s|  test "g", do: assert(Fx.A.g(:y) == :ok)|)
      })

    stand_in(root, %{
      "test/fx/a_test.exs" => [hang: ["f", "h"]],
      "test/fx/c_test.exs" => [fail: ["g"]]
    })

    Replay.run(["--count", "3", "--seed", "1", "--timeout", "8000"])

    assert_received {:mix_shell, :info, ["gatehouse.reach.replay: 3 function(s), 0 miss(es)"]}

    assert_received {:mix_shell, :info,
                     [
                       "  lib/fx/a.ex: Fx.A.f - 2 run, 1 selected, timed out; the 1 unselected passed"
                     ]}

    assert unchanged?(root, before)
  end

  test "a fault that hangs an unselected test fails the replay", %{tmp_dir: root} do
    built =
      hang(~s|name = "A"\n      Module.concat(Fx, name).g(:y)|) <>
        ~s|  test "f", do: assert(Fx.A.f() == :ok)\n|

    before =
      project!(root, %{
        "test/fx/a_test.exs" => test_file("A", built),
        "test/fx/c_test.exs" => test_file("C", ~s|  test "g", do: assert(Fx.A.g(:y) == :ok)|)
      })

    stand_in(root, %{
      "test/fx/a_test.exs" => [hang: ["g"], fail: ["f", "h"]],
      "test/fx/c_test.exs" => [fail: ["g"]]
    })

    assert_raise Mix.Error, ~r/0 miss\(es\), 1 timed out/, fn ->
      Replay.run(["--count", "3", "--seed", "1", "--timeout", "8000"])
    end

    assert_received {:mix_shell, :error,
                     [
                       "  timed out: lib/fx/a.ex: Fx.A.g  test/fx/a_test.exs, not selected, " <>
                         "did not finish in 8000 ms"
                     ]}

    assert unchanged?(root, before)
  end
end
