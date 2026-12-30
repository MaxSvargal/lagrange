defmodule Gatehouse.Tests.ReachReplayTest do
  @moduledoc """
  `testing/FR-1298/S1` -- a replay where every failing test file is in the node selection reports no miss.
  `testing/FR-1298/S2` -- a replay names the function and the test file the node selection missed.
  `testing/FR-1298/S5` -- an unselected failure that passes its second run under the same fault is named as not repeated, not a miss.
  A selected test file does not run, a fault that hangs an unselected one
  fails the replay, and a test file that also fails without the fault is no miss.
  `testing/FR-1357/S1` -- a replay refuses a tree with an uncommitted change, naming the path.
  `testing/FR-1357/S2` -- a replay killed with SIGKILL while its fault is on disk leaves the committed tree.
  """
  # protects: testing/FR-1298
  # protects: testing/FR-1357
  # guards: Mix.Tasks.Gatehouse.Reach.Replay
  use ExUnit.Case, async: true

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

  @select """
    test "f", do: assert(Fx.A.f() == :ok)
  """

  setup %{tmp_dir: root} do
    Config.put_scoped(:root, root)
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
    Gatehouse.CodeLinksFixture.record(root, Gatehouse.Tests.Store.default(root))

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

    assert_received {:mix_shell, :info,
                     ["  lib/fx/g.ex: Fx.G.k - 2 reached, 2 selected, 0 run, 0 failed"]}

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

    Config.put_scoped(:mix_test, fn _root, _app, tests, _env, _timeout ->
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

  test "only a test file the node selection skips runs", %{tmp_dir: root} do
    before =
      project!(root, %{
        "test/fx/a_test.exs" => test_file("A", hang("Fx.A.f()")),
        "test/fx/c_test.exs" => test_file("C", ~s|  test "g", do: assert(Fx.A.g(:y) == :ok)|)
      })

    stand_in(root, %{
      "test/fx/a_test.exs" => [hang: ["f", "h"]],
      "test/fx/c_test.exs" => [fail: ["g"]]
    })

    Replay.run(["--count", "3", "--seed", "1"])

    assert_received {:mix_shell, :info, ["gatehouse.reach.replay: 3 function(s), 0 miss(es)"]}

    assert_received {:mix_shell, :info,
                     ["  lib/fx/a.ex: Fx.A.f - 2 reached, 1 selected, 1 run, 0 failed"]}

    assert unchanged?(root, before)
  end

  test "a test file that fails without the fault too is no miss", %{tmp_dir: root} do
    before =
      project!(root, %{
        "test/fx/a_test.exs" => test_file("A", ~s|  test "f", do: assert(Fx.A.f() == :no)|),
        "test/fx/c_test.exs" => test_file("C", ~s|  test "g", do: assert(Fx.A.g(:y) == :ok)|)
      })

    Config.put_scoped(:mix_test, fn _root, _app, tests, _env, _timeout ->
      if "test/fx/a_test.exs" in tests,
        do: {:exit, 2, "     test/fx/a_test.exs:1\n"},
        else: {:exit, 0, ""}
    end)

    Replay.run(["--count", "3", "--seed", "1"])

    assert_received {:mix_shell, :info,
                     ["  lib/fx/a.ex: Fx.A.g - 2 reached, 1 selected, 1 run, 1 failed"]}

    assert_received {:mix_shell, :info,
                     ["  fails without the fault too: lib/fx/a.ex: Fx.A.g  test/fx/a_test.exs"]}

    assert_received {:mix_shell, :info, ["gatehouse.reach.replay: 3 function(s), 0 miss(es)"]}
    assert unchanged?(root, before)
  end

  test "a test file broken without a fault runs under no later one", %{tmp_dir: root} do
    project!(root, %{
      "test/fx/a_test.exs" => test_file("A", "  test \"none\", do: assert(:a == :b)"),
      "test/fx/c_test.exs" => test_file("C", ~s|  test "g", do: assert(Fx.A.g(:y) == :ok)|),
      "test/fx/d_test.exs" => test_file("D", @select)
    })

    test = self()

    Config.put_scoped(:mix_test, fn _root, _app, tests, _env, _timeout ->
      send(test, {:ran, faulted(root), tests})

      if "test/fx/d_test.exs" in tests,
        do: {:exit, 2, "     test/fx/d_test.exs:1\n"},
        else: {:exit, 0, ""}
    end)

    Replay.run(["--count", "3", "--seed", "1"])

    assert_received {:mix_shell, :info, ["gatehouse.reach.replay: " <> summary]}
    assert summary =~ "3 function(s), 0 miss(es)"

    under_a_fault =
      for {:ran, [_ | _], tests} <- drained(), "test/fx/d_test.exs" in tests, do: tests

    assert length(under_a_fault) <= 1
  end

  test "a fault runs at most the test files it is given", %{tmp_dir: root} do
    others = for n <- 1..3, into: %{}, do: {"test/fx/f#{n}_test.exs", test_file("F#{n}", @select)}

    project!(
      root,
      Map.put(
        others,
        "test/fx/c_test.exs",
        test_file("C", "  test \"g\", do: assert(Fx.A.g(:y) == :ok)")
      )
    )

    test = self()

    Config.put_scoped(:mix_test, fn _root, _app, tests, _env, _timeout ->
      send(test, {:ran, faulted(root), tests})
      {:exit, 0, ""}
    end)

    Replay.run(["--count", "3", "--seed", "1", "--tests", "2"])
    runs = for {:ran, ["g"], tests} <- drained(), do: tests
    assert [[_, _]] = runs

    assert_received {:mix_shell, :info,
                     ["  lib/fx/a.ex: Fx.A.g - 4 reached, 1 selected, 2 run, 0 failed"]}
  end

  test "no fault starts after the replay's minutes", %{tmp_dir: root} do
    before =
      project!(root, %{
        "test/fx/a_test.exs" => test_file("A", @select),
        "test/fx/c_test.exs" => test_file("C", ~s|  test "g", do: assert(Fx.A.g(:y) == :ok)|)
      })

    Replay.run(["--count", "3", "--seed", "1", "--minutes", "0"])
    assert_received {:mix_shell, :info, ["gatehouse.reach.replay: 0 function(s), 0 miss(es)"]}
    assert unchanged?(root, before)
  end

  defp drained(seen \\ []) do
    receive do
      {:ran, _, _} = run -> drained([run | seen])
    after
      0 -> Enum.reverse(seen)
    end
  end

  test "a run that stops before its tests failed each of them", %{tmp_dir: root} do
    project!(root, %{
      "test/fx/a_test.exs" => test_file("A", @select),
      "test/fx/c_test.exs" => test_file("C", ~s|  test "g", do: assert(Fx.A.g(:y) == :ok)|)
    })

    Config.put_scoped(:mix_test, fn _root, _app, _tests, _env, _timeout ->
      if faulted(root) == ["g"],
        do: {:exit, 1, "** (RuntimeError) the helper stopped"},
        else: {:exit, 0, ""}
    end)

    assert_raise Mix.Error, ~r/1 miss\(es\)/, fn ->
      Replay.run(["--count", "3", "--seed", "1"])
    end

    assert_received {:mix_shell, :error,
                     ["  miss: lib/fx/a.ex: Fx.A.g  failed test/fx/a_test.exs, not selected"]}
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

  @tag scenario: "testing/FR-1357/S1"
  test "a replay refuses a tree with an uncommitted change", %{tmp_dir: root} do
    project!(root, %{
      "test/fx/a_test.exs" => test_file("A", @select),
      "test/fx/c_test.exs" => test_file("C", ~s|  test "g", do: assert(Fx.A.g(:y) == :ok)|)
    })

    edited = String.replace(@a, "def f, do: Fx.B.h()", "def f, do: Fx.B.h() # a person's edit")
    File.write!(Path.join(root, "lib/fx/a.ex"), edited)
    test = self()

    Config.put_override(:mix_test, fn _root, _app, _tests, _env, _timeout ->
      send(test, :ran)
      {:exit, 0, ""}
    end)

    on_exit(fn -> Config.delete_override(:mix_test) end)

    assert_raise Mix.Error, ~r/lib\/fx\/a\.ex/, fn ->
      Replay.run(["--count", "1", "--seed", "1"])
    end

    refute_received :ran
    assert File.read!(Path.join(root, "lib/fx/a.ex")) == edited
  end

  # The replay in an `elixir` process of its own, its `mix test` child a
  # stand-in that passes the run without a fault and, once a fault is on
  # disk, says so and waits forever.
  defp child(root) do
    """
    Gatehouse.Config.put_override(:root, #{inspect(root)})

    Gatehouse.Config.put_override(:mix_test, fn root, _app, _tests, _env, _timeout ->
      faulted =
        root
        |> Path.join("lib/**/*.ex")
        |> Path.wildcard()
        |> Enum.any?(&(File.read!(&1) =~ "gatehouse.reach.replay: injected fault"))

      if faulted do
        IO.puts("faulted")
        Process.sleep(:infinity)
      end

      {:exit, 0, ""}
    end)

    Gatehouse.Tests.ReachReplay.run(#{inspect(root)}, 1, 1)
    """
  end

  @tag scenario: "testing/FR-1357/S2"
  test "a replay killed with SIGKILL under its fault leaves the committed tree", %{
    tmp_dir: root
  } do
    before =
      project!(root, %{
        "test/fx/a_test.exs" => test_file("A", @select),
        "test/fx/c_test.exs" => test_file("C", ~s|  test "g", do: assert(Fx.A.g(:y) == :ok)|)
      })

    script = Path.join(System.tmp_dir!(), "replay-#{System.unique_integer([:positive])}.exs")
    File.write!(script, child(root))
    on_exit(fn -> File.rm(script) end)
    paths = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

    port =
      Port.open(
        {:spawn_executable, System.find_executable("elixir")},
        [:binary, :exit_status, :stderr_to_stdout, args: paths ++ [script]]
      )

    {:os_pid, pid} = Port.info(port, :os_pid)
    assert heard(port, "faulted") =~ "faulted"
    refute unchanged?(root, before)

    {_, 0} = System.cmd("kill", ["-KILL", to_string(pid)])
    assert_receive {^port, {:exit_status, 137}}, 30_000

    assert restored?(root, before, 200)
    assert {"", 0} = System.cmd("git", ["status", "--porcelain"], cd: root)
  end

  defp heard(port, word, seen \\ "") do
    receive do
      {^port, {:data, data}} ->
        seen = seen <> data
        if seen =~ word, do: seen, else: heard(port, word, seen)

      {^port, {:exit_status, status}} ->
        flunk("the replay exited #{status} before its fault: #{seen}")
    after
      120_000 -> flunk("the replay wrote no fault in 120 s: #{seen}")
    end
  end

  # The guard writes the file back once it reads end of file; up to `tries`
  # looks, 50 ms apart.
  defp restored?(root, before, tries) do
    cond do
      unchanged?(root, before) ->
        true

      tries == 0 ->
        false

      true ->
        Process.sleep(50)
        restored?(root, before, tries - 1)
    end
  end
end
