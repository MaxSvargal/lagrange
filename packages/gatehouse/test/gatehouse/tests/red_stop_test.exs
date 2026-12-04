defmodule Gatehouse.Tests.RedStopTest do
  @moduledoc """
  A red step under the stop rule reruns failures alone in the order their
  lanes failed, stops at the first test that fails alone, and counts and
  names what it did not start or rerun (`testing/FR-1302`).
  """
  use ExUnit.Case, async: true
  # protects: testing/FR-1302: a red step stops its reruns alone at the first confirmed
  # failure and names every item and failed test it skipped

  alias Gatehouse.{Gates, Result, Step}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 120_000

  # The lane runner keeps its records under the root's repository, as a gate
  # in a checkout does; the tmp folder is fenced from the enclosing one.
  setup %{tmp_dir: root} do
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    :ok
  end

  # A lane runner in its own BEAM: a pool of `units` lanes, the lanes read
  # from the file given, the step's error and stats printed.
  @runner """
  Application.ensure_all_started(:mix)

  defmodule Table do
    def base_lanes, do: []
    def split(_name), do: :single
  end

  [path, units] = System.argv()

  Process.register(
    Gatehouse.Tests.Lanes.slot_pool(units: String.to_integer(units), free: fn -> nil end),
    :gatehouse_lane_slots
  )

  {lanes, opts} = path |> File.read!() |> :erlang.binary_to_term()

  try do
    Gatehouse.Tests.Lanes.run(lanes, nil, [root: File.cwd!(), table: Table, compile: false] ++ opts)
    IO.puts("step: green")
  rescue
    error in Mix.Error -> IO.puts("step error: " <> error.message)
  end

  stats = Process.get(:gatehouse_step_stats) || %{}
  IO.puts("stats:" <> Base.encode64(:erlang.term_to_binary(stats)))
  """

  # A `mix` whose lane run of `a` fails one test at once, whose lane run of
  # `b` fails three tests a moment later, and whose every rerun alone fails
  # and is logged in `reruns`.
  @mix """
  #!/bin/sh
  case "$1" in
    compile) exit 0 ;;
  esac
  case "$*" in
    *location:*)
      echo "$(basename "$PWD") $*" >> "$RERUNS"
      for arg in "$@"; do
        case "$arg" in
          location:*) printf '  1) test scripted (Scripted.Test)\\n     %s\\n\\n' "${arg#location:}" ;;
        esac
      done
      exit 1
      ;;
  esac
  case "$(basename "$PWD")" in
    a)
      sleep 0.5
      printf '  1) test one (A.Test)\\n     test/a_test.exs:3\\n\\n1 test, 1 failure\\n'
      exit 1
      ;;
    b)
      sleep 2
      printf '  1) test one (B.Test)\\n     test/b_test.exs:3\\n\\n'
      printf '  2) test two (B.Test)\\n     test/b_test.exs:7\\n\\n'
      printf '  3) test three (B.Test)\\n     test/b_test.exs:11\\n\\n3 tests, 3 failures\\n'
      exit 1
      ;;
  esac
  """

  defp run_step(tmp, lanes, units, opts, env \\ []) do
    path = Path.join(tmp, "lanes-#{System.unique_integer([:positive])}.etf")
    File.write!(path, :erlang.term_to_binary({lanes, opts}))
    code_path = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

    env =
      [
        {"GATEHOUSE_HEAVY_PORT", Integer.to_string(Gatehouse.Ports.free_block(5))},
        {"GATEHOUSE_MACHINE_SLOTS", "#{units}"},
        {"XDG_STATE_HOME", tmp},
        {"GATEHOUSE_HEAVY_RUN", nil},
        {"GATEHOUSE_HOST_HEAVY_RUNS", nil},
        {"GATEHOUSE_MACHINE_SLOT", nil},
        {"GATEHOUSE_TEST_PASSES", nil},
        {"GATEHOUSE_KEEP_GOING", nil}
      ] ++ env

    {out, 0} =
      System.cmd("elixir", code_path ++ ["-e", @runner, path, "#{units}"],
        cd: tmp,
        env: env,
        stderr_to_stdout: true
      )

    [_, encoded] = Regex.run(~r/^stats:(\S+)$/m, out)
    {out, encoded |> Base.decode64!() |> :erlang.binary_to_term()}
  end

  # Lanes `a` and `b` on the scripted `mix`, two at once.
  defp two_red_lanes(tmp) do
    bin = Path.join(tmp, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "mix"), @mix)
    File.chmod!(Path.join(bin, "mix"), 0o755)
    for dir <- ~w(a b), do: File.mkdir_p!(Path.join(tmp, dir))

    env = [
      {"PATH", bin <> ":" <> System.get_env("PATH")},
      {"RERUNS", Path.join(tmp, "reruns")}
    ]

    for name <- ~w(a b), do: {name, name, ["test/#{name}_test.exs"], env}
  end

  defp reruns(tmp) do
    case File.read(Path.join(tmp, "reruns")) do
      {:ok, text} -> text |> String.split("\n", trim: true) |> Enum.map(&hd(String.split(&1)))
      {:error, :enoent} -> []
    end
  end

  @tag scenario: "testing/FR-1302/S1"
  test "a confirmed failure ends the reruns", %{tmp_dir: tmp} do
    {out, stats} = run_step(tmp, two_red_lanes(tmp), 2, keep_going: false, alone_reruns: 3)

    assert reruns(tmp) == ["a"], out
    assert out =~ ~r/step error: the suite failed in: .*a/, out
    assert out =~ "fails alone: test/a_test.exs:3 (a)"

    assert out =~
             "not rerun after a failed alone (GATEHOUSE_KEEP_GOING=1 reruns every failure): " <>
               "test/b_test.exs:3 (b), test/b_test.exs:7 (b), test/b_test.exs:11 (b)"

    assert stats["not_rerun"] == 3
    assert stats["fails_alone"] == ["test/a_test.exs:3 (a)"]
    refute Map.has_key?(stats, "not_passed")
    assert stats["not_started"] == 0
  end

  @tag scenario: "testing/FR-1302/S2"
  test "the summary row counts what did not start", %{tmp_dir: tmp} do
    names = for n <- 1..20, do: "l" <> String.pad_leading("#{n}", 2, "0")

    lanes =
      for name <- names do
        script = Path.join(tmp, name <> ".sh")
        exit = if name == "l03", do: "exit 1\n", else: ""
        File.write!(script, "#!/bin/sh\necho #{name} >> started\n" <> exit)
        File.chmod!(script, 0o755)
        {name, "", {:script, "./" <> name <> ".sh"}, []}
      end

    {out, stats} = run_step(tmp, lanes, 1, keep_going: false)

    assert tmp |> Path.join("started") |> File.read!() |> String.split() == ~w(l01 l02 l03)

    not_started = Enum.drop(names, 3)

    assert out =~
             "not started after the first failure, in l03 (GATEHOUSE_KEEP_GOING=1 starts every lane): " <>
               Enum.join(not_started, ", ")

    assert stats["not_started"] == 17

    row =
      Gates.summary([
        %Result{
          step: %Step{
            name: "affected",
            run: &Function.identity/1,
            fix: {:run, "mix gatehouse.affected"}
          },
          status: :failed,
          seconds: 1.0,
          stats: stats
        }
      ])

    assert row =~ "FAILED"
    assert row =~ "17 items not started, 0 failed tests not rerun"
  end

  @tag scenario: "testing/FR-1302/S3"
  test "keep going reruns every failure", %{tmp_dir: tmp} do
    {out, stats} = run_step(tmp, two_red_lanes(tmp), 2, keep_going: true, alone_reruns: 3)

    assert Enum.sort(reruns(tmp)) == ~w(a b), out
    refute out =~ "not rerun"
    refute Map.get(stats, "not_rerun", 0) > 0
  end
end
