defmodule Gatehouse.Tests.RerunOneBootTest do
  @moduledoc """
  A partition's failed tests rerun in at most three boots, in parallel only
  when every failure is rerun, and a failing test stays red
  (`testing/FR-1471`, `testing/FR-1472`, `testing/FR-1473`).
  """
  use ExUnit.Case, async: true
  # protects: testing/FR-1471: the rerun phase pays one boot per partition, not one per test

  alias Gatehouse.Tests.Lanes

  @moduletag timeout: 300_000
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Table do
    def base_lanes, do: []
    def split(_name), do: :single
    def at_once, do: 4
  end

  setup %{tmp_dir: tmp} do
    root = Path.join(tmp, "proj")
    File.mkdir_p!(root)
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    Gatehouse.Config.put_scoped(:heavy_port, Gatehouse.Ports.heavy_port())
    pool = Lanes.slot_pool(units: 4, free: fn -> nil end)
    on_exit(fn -> Process.exit(pool, :kill) end)
    %{root: root, tmp: tmp, pool: pool}
  end

  defp run(lanes, %{root: root, pool: pool}, opts \\ []) do
    Lanes.run(
      lanes,
      nil,
      [root: root, table: Table, slots: pool, compile: false, alone_reruns: 3, metered: false] ++
        opts
    )
  end

  # An app whose test file counts each test's runs in `<n>.count`; `fails`
  # names the runs of each test that fail, `:always` every run.
  defp app(root, name, fails) do
    File.mkdir_p!(Path.join(root, "#{name}/test"))

    File.write!(Path.join(root, "#{name}/mix.exs"), """
    defmodule #{Macro.camelize(name)}.MixProject do
      use Mix.Project

      def project, do: [app: :#{name}, version: "0.1.0", elixir: "~> 1.17", deps: []]
    end
    """)

    File.write!(Path.join(root, "#{name}/test/test_helper.exs"), "ExUnit.start()\n")

    tests =
      for {test, runs} <- fails do
        """
          test "#{test}" do
            counter = Path.expand("../#{test}.count", __DIR__)
            File.write!(counter, "x", [:append])
            n = counter |> File.read!() |> byte_size()
            if #{inspect(runs)} == :always or n in #{inspect(runs)}, do: flunk("run \#{n}")
          end
        """
      end

    File.write!(Path.join(root, "#{name}/test/#{name}_test.exs"), """
    defmodule #{Macro.camelize(name)}.CountedTest do
      use ExUnit.Case, async: true

    #{Enum.join(tests, "\n")}
    end
    """)

    [{name, name, [], [{"MIX_ENV", "test"}]}]
  end

  # `lanes` with a `mix` ahead on PATH that logs each rerun boot, then runs the real one.
  defp counting(lanes, tmp) do
    bin = Path.join(tmp, "counting")
    File.mkdir_p!(bin)
    real = System.find_executable("mix")

    File.write!(Path.join(bin, "mix"), """
    #!/bin/sh
    case "$*" in *location:*) echo boot >> "#{tmp}/boots" ;; esac
    exec "#{real}" "$@"
    """)

    File.chmod!(Path.join(bin, "mix"), 0o755)
    path = {"PATH", bin <> ":" <> System.get_env("PATH")}
    for {name, dir, args, env} <- lanes, do: {name, dir, args, [path | env]}
  end

  defp boots(tmp) do
    case File.read(Path.join(tmp, "boots")) do
      {:ok, text} -> text |> String.split("\n", trim: true) |> length()
      {:error, :enoent} -> 0
    end
  end

  defp runs(root, name, test),
    do: root |> Path.join("#{name}/#{test}.count") |> File.read!() |> byte_size()

  defp shell_lines do
    receive do
      {:mix_shell, _kind, [line]} -> [line | shell_lines()]
    after
      0 -> []
    end
  end

  # A `mix` whose lane runs of `a1` to `aN` each fail `FAILS` tests, and whose
  # reruns print `REPEAT` rounds, log their start and end, and wait until
  # every lane's rerun has started when `PARALLEL` is set.
  @mix """
  #!/bin/sh
  case "$1" in compile) exit 0 ;; esac
  case "$*" in
    *location:*)
      echo "start $(basename "$PWD")" >> "$RERUNS"
      if [ -n "$PARALLEL" ]; then
        tries=0
        while [ "$(grep -c '^start' "$RERUNS")" -lt "$PARALLEL" ]; do
          tries=$((tries + 1)); [ "$tries" -gt 150 ] && exit 1
          sleep 0.1
        done
      fi
      echo "Running ExUnit with seed: 1, max_cases: 1"
      for arg in "$@"; do
        case "$arg" in
          location:*) n="${arg##*:}"; printf '  * test t%s (0.1ms) [L#%s]\\n' "$n" "$n" ;;
        esac
      done
      echo "end $(basename "$PWD")" >> "$RERUNS"
      if [ -n "$RERUN_FAIL" ]; then
        printf '  1) test t1 (One.Test)\\n     test/one_test.exs:1\\n\\n'
        exit 1
      fi
      exit 0
      ;;
  esac
  [ -n "$LANE_SLEEP" ] && sleep "$LANE_SLEEP"
  n=1
  while [ "$n" -le "$FAILS" ]; do
    printf '  %s) test t%s (One.Test)\\n     test/one_test.exs:%s\\n\\n' "$n" "$n" "$n"
    n=$((n + 1))
  done
  printf '%s tests, %s failures\\n' "$FAILS" "$FAILS"
  exit 1
  """

  defp stub_lanes(tmp, count, fails, extra \\ []) do
    bin = Path.join(tmp, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "mix"), @mix)
    File.chmod!(Path.join(bin, "mix"), 0o755)

    env =
      [
        {"PATH", bin <> ":" <> System.get_env("PATH")},
        {"RERUNS", Path.join(tmp, "reruns")},
        {"FAILS", "#{fails}"}
      ] ++ extra

    for n <- 1..count do
      File.mkdir_p!(Path.join(tmp, "proj/a#{n}"))
      {"a#{n}", "a#{n}", ["test/one_test.exs"], env}
    end
  end

  defp events(tmp) do
    case File.read(Path.join(tmp, "reruns")) do
      {:ok, text} -> text |> String.split("\n", trim: true) |> Enum.map(&String.split/1)
      {:error, :enoent} -> []
    end
  end

  @tag scenario: "testing/FR-1471/S1"
  test "seventeen failures need at most one boot per partition", %{tmp: tmp} = context do
    lanes = stub_lanes(tmp, 4, 5)
    assert {:warned, _detail} = run(lanes, context, keep_going: true)

    boots = Enum.count(events(tmp), &(hd(&1) == "start"))
    assert boots == 4
  end

  @tag scenario: "testing/FR-1471/S2"
  test "a red round does not cut the other tests' runs short",
       %{root: root, tmp: tmp} = context do
    lanes = root |> app("pair", [{"a", [1, 2]}, {"b", [1]}]) |> counting(tmp)

    error = assert_raise Mix.Error, fn -> run(lanes, context) end

    assert error.message =~ "fails alone: test/pair_test.exs:"
    assert runs(root, "pair", "a") == 2
    assert runs(root, "pair", "b") == 4
    assert boots(tmp) <= 3

    lines = shell_lines()
    assert Enum.any?(lines, &(&1 =~ ~r/^  pair: fails alone on rerun 1 of 3: /))
    assert Enum.any?(lines, &(&1 =~ ~r/^  pair: passes alone 3 times, failed under load: /))
  end

  @tag scenario: "testing/FR-1472/S1"
  test "reruns overlap with keep going", %{tmp: tmp} = context do
    lanes = stub_lanes(tmp, 4, 1, [{"PARALLEL", "4"}])
    assert {:warned, _detail} = run(lanes, context, keep_going: true)

    ends = for ["end" | _] <- events(tmp), do: :end
    assert length(ends) == 4
  end

  @tag scenario: "testing/FR-1472/S2"
  test "the stop rule keeps reruns in order", %{tmp: tmp} = context do
    [first, second] = stub_lanes(tmp, 2, 1, [{"RERUN_FAIL", "1"}])
    {name, dir, args, env} = second
    second = {name, dir, args, [{"LANE_SLEEP", "2"} | env]}

    error = assert_raise Mix.Error, fn -> run([first, second], context, keep_going: false) end

    assert error.message =~ "fails alone: test/one_test.exs:1 (a1)"
    assert error.message =~ "not rerun after a1 failed alone"
    assert error.message =~ "test/one_test.exs:1 (a2)"
    assert for(["start", lane] <- events(tmp), do: lane) == ["a1"]
  end

  @tag scenario: "testing/FR-1473/S1"
  test "a real failure is not hidden by batching", %{root: root, tmp: tmp} = context do
    lanes = root |> app("mixed", [{"bug", :always}, {"flake", [1]}]) |> counting(tmp)

    error = assert_raise Mix.Error, fn -> run(lanes, context) end

    assert error.message =~ "fails alone: test/mixed_test.exs:"
    assert runs(root, "mixed", "bug") == 2
    assert runs(root, "mixed", "flake") == 2 + 2
    assert boots(tmp) <= 3

    lines = shell_lines()
    assert Enum.any?(lines, &(&1 =~ ~r/^  mixed: fails alone on rerun 1 of 3: /))
    assert Enum.any?(lines, &(&1 =~ ~r/^  mixed: passes alone 3 times, failed under load: /))
  end
end
