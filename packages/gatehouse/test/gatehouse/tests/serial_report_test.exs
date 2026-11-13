defmodule Gatehouse.Tests.SerialReportTest do
  # protects: testing/FR-1245: the serial report ranks modules by the seconds each adds to a
  # run's wall time, and the test step prints the five that bounded it.
  use ExUnit.Case, async: false

  alias Gatehouse.Tests.{SerialReport, Store}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp fixture(dir, file, async?, fixture?) do
    path = Path.join(dir, file)
    File.mkdir_p!(Path.dirname(path))

    File.write!(path, """
    defmodule #{Macro.camelize(Path.basename(file, ".exs"))} do
      use ExUnit.Case, async: #{async?}
      #{if fixture?, do: "setup_all do\n    :ok\n  end", else: ""}
    end
    """)
  end

  defp record(store, file, ms, tests) do
    Store.record_duration(store, file, :plain, ms)
    Store.record_test_durations(store, file, Map.new(1..tests, &{"t#{&1}", div(ms, tests)}))
  end

  defp seed(%{tmp_dir: dir}) do
    store = Path.join(dir, "store/x-passes")
    fixture(dir, "apps/a/test/prepush_test.exs", false, false)
    fixture(dir, "apps/a/test/checkouts_test.exs", false, true)
    fixture(dir, "apps/a/test/lanes_test.exs", true, false)
    record(store, "apps/a/test/prepush_test.exs", 857_000, 31)
    record(store, "apps/a/test/checkouts_test.exs", 626_000, 16)
    record(store, "apps/a/test/lanes_test.exs", 400_000, 8)
    Store.record_duration(store, "max-cases", :max_cases, 8)
    %{dir: dir, store: store}
  end

  setup :seed

  @tag subject: "testing/FR-1245/S1"
  test "S1: sync modules rank by their whole time, async by time over the cases", ctx do
    rows = SerialReport.rows(ctx.store, ctx.dir, 8)

    assert Enum.map(rows, &{Path.basename(&1.file), div(&1.ms, 1000), &1.async?}) == [
             {"prepush_test.exs", 857, false},
             {"checkouts_test.exs", 626, false},
             {"lanes_test.exs", 50, true}
           ]

    assert Enum.map(rows, & &1.tests) == [31, 16, 8]
    assert Enum.map(rows, & &1.fixture?) == [false, true, false]

    [first | lines] = SerialReport.lines(rows)
    assert first =~ "1483 of 1533 s"
    assert Enum.at(lines, 1) =~ "shares a fixture"
    assert Enum.at(lines, 0) =~ "857 s"
    assert Enum.at(lines, 2) =~ "50 s"
  end

  @tag subject: "testing/FR-1245/S1"
  test "S1: the task reads the cases the lanes recorded", ctx do
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)

    Mix.Tasks.Gatehouse.Durations.run(["--serial", "--root", ctx.dir, "--store", ctx.store])

    assert_received {:mix_shell, :info, [first]}
    assert first =~ "1483 of 1533 s"
    assert_received {:mix_shell, :info, [row]}
    assert row =~ "857 s"
  end

  @tag subject: "testing/FR-1245/S2"
  test "S2: the step prints the five rows that bounded it, for the files it ran", ctx do
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)

    for n <- 1..6 do
      file = "apps/a/test/extra#{n}_test.exs"
      fixture(ctx.dir, file, false, false)
      record(ctx.store, file, n * 1000, 2)
    end

    files =
      ["apps/a/test/lanes_test.exs", "apps/a/test/prepush_test.exs"] ++
        for n <- 1..6, do: "apps/a/test/extra#{n}_test.exs"

    SerialReport.print_step(files, ctx.dir, ctx.store, 8)

    {:messages, messages} = Process.info(self(), :messages)
    printed = for {:mix_shell, :info, [line]} <- messages, do: line
    rows = Enum.filter(printed, &(&1 =~ ~r/\d+ s /))

    assert length(rows) == 5
    assert hd(rows) =~ "prepush_test.exs"
    refute Enum.any?(printed, &(&1 =~ "checkouts_test"))
  end

  @tag subject: "testing/FR-1245/S3"
  test "S3: an empty store reports nothing and fails nothing", %{tmp_dir: dir} do
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
    empty = Path.join(dir, "empty/x-passes")

    assert :ok == Mix.Tasks.Gatehouse.Durations.run(["--serial", "--root", dir, "--store", empty])
    assert_received {:mix_shell, :info, [line]}
    assert line =~ "no module is recorded"

    assert :ok == SerialReport.print_step(["apps/a/test/none_test.exs"], dir, empty, 8)
  end
end
