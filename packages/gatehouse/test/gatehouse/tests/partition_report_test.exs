defmodule Gatehouse.Tests.PartitionReportTest do
  @moduledoc """
  A full run (`mix gatehouse.lanes` with no arguments) prints each lane's
  totals whatever the gate, a partition's own files with its async and sync
  seconds, one line for the partitioned lane once its last partition ends or
  is stopped, and a red partition's rerun command (`testing/FR-1421`, design
  D4). Each fixture test writes its partition and file name to a log, so a
  partition's file counts are checked against what ExUnit ran there.
  """
  use ExUnit.Case, async: true
  # protects: testing/FR-1421 - a full run reports each partition and the merged lane

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  # A full run in its own BEAM, as `mix gatehouse.lanes` runs it: the lane
  # `test` over the fixture app, 3 partitions, `units` lanes at once.
  @runner """
  Application.ensure_all_started(:mix)

  [root, units] = System.argv()
  units = String.to_integer(units)

  defmodule Table do
    def base_lanes, do: [{"test", "app", [], [{"MIX_ENV", "test"}]}]
    def split(_name), do: :partitioned
    def partitions, do: 3
    def at_once, do: String.to_integer(System.fetch_env!("FIXTURE_UNITS"))
  end

  Process.register(
    Gatehouse.Tests.Lanes.slot_pool(units: units, free: fn -> nil end, settle: 0),
    :gatehouse_lane_slots
  )

  try do
    Gatehouse.Tests.Lanes.main([],
      root: root,
      table: Table,
      compile: false,
      metered: false,
      alone_reruns: 1
    )

    IO.puts("step: green")
  rescue
    error in Mix.Error -> IO.puts("step error: " <> error.message)
  end
  """

  @files ~w(a_test.exs b_test.exs c_test.exs d_test.exs e_test.exs f_test.exs)
  @sync ~w(c_test.exs f_test.exs)

  setup %{tmp_dir: tmp} do
    root = Path.join(tmp, "proj")
    app = Path.join(root, "app")
    File.mkdir_p!(Path.join(app, "test"))
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)

    File.write!(Path.join(app, "mix.exs"), """
    defmodule Fixture.MixProject do
      use Mix.Project

      def project, do: [app: :fixture, version: "0.1.0", elixir: "~> 1.17", deps: []]
    end
    """)

    File.write!(Path.join(app, "test/test_helper.exs"), "ExUnit.start()\n")
    %{root: root, app: app, ran: Path.join(tmp, "ran.log")}
  end

  # Six files of two tests each, `c` and `f` serial; each test writes its
  # partition and file name to `ran`. `extra` adds tests to a file.
  defp fixture(%{root: root, app: app, ran: ran}, extra \\ %{}) do
    for file <- @files do
      module = Macro.camelize(Path.basename(file, ".exs"))

      File.write!(Path.join(app, "test/#{file}"), """
      defmodule Fixture.#{module} do
        use ExUnit.Case, async: #{file not in @sync}

        for n <- 1..2 do
          test "t\#{n}" do
            partition = System.get_env("MIX_TEST_PARTITION")
            File.write!(#{inspect(ran)}, "\#{partition} #{file}\\n", [:append])
          end
        end
      #{Map.get(extra, file, "")}
      end
      """)
    end

    {_, 0} = System.cmd("git", ["add", "app"], cd: root)
  end

  defp run(%{tmp_dir: tmp, root: root}, units) do
    code_path = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

    env = [
      {"FIXTURE_UNITS", "#{units}"},
      {"GATEHOUSE_HEAVY_PORT", Integer.to_string(Gatehouse.Ports.free_block(5))},
      {"GATEHOUSE_MACHINE_SLOTS", "#{units}"},
      {"XDG_STATE_HOME", tmp},
      {"GATEHOUSE_HEAVY_RUN", nil},
      {"GATEHOUSE_HOST_HEAVY_RUNS", nil},
      {"GATEHOUSE_MACHINE_SLOT", nil},
      {"GATEHOUSE_TEST_PASSES", nil},
      {"GATEHOUSE_KEEP_GOING", nil},
      {"GATEHOUSE_TEST_PARTITIONS", nil},
      {"GATEHOUSE_TEST_LANES", nil},
      {"GATEHOUSE_TEST_CASES", nil},
      {"MIX_TEST_PARTITION", nil},
      {"MIX_DEPS_PATH", nil},
      {"MIX_BUILD_PATH", nil},
      {"MIX_ENV", nil}
    ]

    {out, 0} =
      System.cmd("elixir", code_path ++ ["-e", @runner, root, "#{units}"],
        cd: tmp,
        env: env,
        stderr_to_stdout: true
      )

    out
  end

  # The files each partition ran, from the tests' own log.
  defp ran(path) do
    path
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.map(&String.split/1)
    |> Enum.group_by(&hd/1, &List.last/1)
    |> Map.new(fn {partition, files} -> {partition, Enum.uniq(files)} end)
  end

  @partition ~r/^lane test-(\d)of3: (\d+) tests, (\d+) async modules, (\d+) sync modules, \d+ s \(async [\d.]+ s, sync [\d.]+ s\)$/m
  @merged ~r/^lane test: 3 partitions, (\d+) tests, (\d+) failures, (\d+) stopped, sum \d+ s(.*)$/m

  @tag scenario: "testing/FR-1421/S1"
  test "a green partitioned lane is reported", context do
    fixture(context)
    out = run(context, 3)

    assert out =~ "step: green", out
    ran = ran(context.ran)
    assert map_size(ran) == 3, inspect(ran)

    lines = Regex.scan(@partition, out, capture: :all_but_first)
    assert length(lines) == 3, out

    for [partition, tests, async, sync] <- lines do
      files = Map.fetch!(ran, partition)
      {serial, parallel} = Enum.split_with(files, &(&1 in @sync))
      assert String.to_integer(async) == length(parallel), "partition #{partition}: " <> out
      assert String.to_integer(sync) == length(serial), "partition #{partition}: " <> out
      assert String.to_integer(tests) == 2 * length(files), out
    end

    assert [[tests, "0", "0", rest]] = Regex.scan(@merged, out, capture: :all_but_first), out
    assert tests == "12"
    assert rest =~ ~r/^, slowest test-\dof3 \d+ s, fastest test-\dof3 \d+ s$/
  end

  @tag scenario: "testing/FR-1421/S2"
  test "a red partition names its rerun", context do
    # By the `--partitions` rule, `b` is the second sorted file: partition 2.
    fixture(context, %{"b_test.exs" => ~s|  test "red", do: flunk("red")|})
    out = run(context, 1)

    assert "b_test.exs" in Map.fetch!(ran(context.ran), "2")
    assert out =~ ~r/step error: the suite failed in: [^\n]*test-2of3/, out
    assert out =~ "MIX_TEST_PARTITION=2 mix test --partitions 3", out

    assert [[_tests, failures, stopped, _rest]] =
             Regex.scan(@merged, out, capture: :all_but_first),
           out

    assert String.to_integer(failures) >= 1
    not_started = length(Regex.scan(~r/test-\dof3: not started/, out))
    assert String.to_integer(stopped) == not_started, out
  end
end
