defmodule Gatehouse.GatesBesideTest do
  use ExUnit.Case, async: true

  alias Gatehouse.{Gates, Result, Step}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # testing/FR-1294: a ceiling that only ends a hung run, never a pace. A wait
  # ends when its message arrives; the host runs lanes at a load far above its cores.
  @ceiling 60_000

  defp step(test, name, opts \\ []) do
    {hold?, opts} = Keyword.pop(opts, :hold, false)
    {fail?, opts} = Keyword.pop(opts, :fail, false)
    {lag, opts} = Keyword.pop(opts, :lag, 0)

    run = fn _argv ->
      send(test, {:started, name, self()})
      if hold?, do: receive(do: (:release -> :ok))
      # The injected slowness: the step takes `lag` ms to end after its release.
      receive do
      after
        lag -> :ok
      end

      send(test, {:ended, name})
      if fail?, do: {:error, "#{name} failed on purpose"}, else: :ok
    end

    struct!(Step, [name: name, run: run, fix: {:edit, "the #{name} file"}] ++ opts)
  end

  defp gate(suites_needs, held, lag \\ 0) do
    test = self()

    [
      step(test, "compile"),
      step(test, "format", needs: ["compile"], hold: "format" in held),
      step(test, "text", needs: ["compile"], after: [], hold: "text" in held),
      step(test, "affected", needs: suites_needs, after: [], suites: true, hold: true, lag: lag),
      step(test, "package_repeat", needs: ["compile", "format", "text"], after: ["affected"])
    ]
  end

  @tag scenario: "testing/FR-1115/S1"
  test "S1 the steps the suites do not read run while the suites run" do
    assert_beside(0)
  end

  # testing/FR-1294/S1: the suites step takes 6 s to end after its release, a
  # loaded host's pace. The next step starts when the suites end, not at 5 s.
  @tag scenario: "testing/FR-1294/S1"
  @tag timeout: 120_000
  test "S1 a slow end of the suites still starts the next step" do
    assert_beside(6_000)
  end

  defp assert_beside(lag) do
    steps = gate(["compile"], [], lag)
    task = Task.async(fn -> Gates.run(steps) end)

    assert_receive {:started, "affected", suites}, @ceiling
    assert_receive {:ended, "format"}, @ceiling
    assert_receive {:ended, "text"}, @ceiling
    refute_receive {:started, "package_repeat", _}, 100

    send(suites, :release)
    assert_receive {:started, "package_repeat", _}, @ceiling

    results = Task.await(task, @ceiling)

    assert Enum.map(results, &{&1.step.name, &1.status}) == [
             {"compile", :ok},
             {"format", :ok},
             {"text", :ok},
             {"affected", :ok},
             {"package_repeat", :ok}
           ]
  end

  @tag scenario: "testing/FR-1115/S2"
  test "S2 a declared edge keeps its step before the suites" do
    steps = gate(["compile", "format"], ["format", "text"])
    task = Task.async(fn -> Gates.run(steps) end)

    assert_receive {:started, "format", format}, @ceiling
    assert_receive {:started, "text", text}, @ceiling
    refute_receive {:started, "affected", _}, 100

    send(format, :release)
    assert_receive {:started, "affected", suites}, @ceiling
    refute_received {:ended, "text"}

    send(text, :release)
    send(suites, :release)
    assert Enum.all?(Task.await(task, @ceiling), &(&1.status == :ok))
  end

  @runner """
  Application.ensure_all_started(:mix)
  [units, name | _] = System.argv()

  Process.register(
    Gatehouse.Tests.Lanes.slot_pool(units: String.to_integer(units), free: fn -> nil end),
    :gatehouse_lane_slots
  )

  mark = fn step ->
    fn _argv ->
      System.cmd("sh", ["-c", "echo start-\#{step} >> log; sleep 0.5; echo end-\#{step} >> log"])
      :ok
    end
  end

  steps =
    for {step, slot} <- [{"a", "step"}, {"b", "step"}, {"c", nil}] do
      %Gatehouse.Step{name: step, run: mark.(step), fix: {:edit, "x"}, after: [], slot: slot}
    end

  if Enum.all?(Gatehouse.Gates.run(steps), &(&1.status == :ok)), do: IO.puts("ok \#{name}")
  """

  defp lines(dir, units, slots) do
    env = [
      {"GATEHOUSE_HEAVY_PORT", Integer.to_string(Gatehouse.Ports.free_block(slots + 2))},
      {"GATEHOUSE_MACHINE_SLOTS", Integer.to_string(slots)},
      {"GATEHOUSE_MACHINE_SLOT", nil},
      {"GATEHOUSE_HEAVY_RUN", nil},
      {"GATEHOUSE_HOST_HEAVY_RUNS", nil},
      {"XDG_STATE_HOME", dir}
    ]

    code_path = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

    assert {out, 0} =
             System.cmd("elixir", code_path ++ ["-e", @runner, "#{units}", "run"],
               cd: dir,
               env: env,
               stderr_to_stdout: true
             )

    assert out =~ "ok run"
    dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true)
  end

  defp in_sequence?(lines) do
    case Enum.filter(lines, &(&1 =~ ~r/-[ab]$/)) do
      [<<"start-", x>>, <<"end-", x>>, <<"start-", _>>, <<"end-", _>>] -> true
      _ -> false
    end
  end

  @tag scenario: "testing/FR-1115/S3"
  @tag timeout: 120_000
  test "S3 with one lane slot, slotted steps run in sequence and the others do not wait", %{
    tmp_dir: dir
  } do
    lines = lines(dir, 1, 4)
    assert in_sequence?(lines)
    assert Enum.find_index(lines, &(&1 == "start-c")) < Enum.find_index(lines, &(&1 =~ "end-"))
  end

  @tag scenario: "testing/FR-1115/S3"
  @tag timeout: 120_000
  test "S3 with one machine seat, slotted steps run in sequence", %{tmp_dir: dir} do
    assert in_sequence?(lines(dir, 4, 1))
  end

  @tag scenario: "testing/FR-1115/S3"
  @tag timeout: 120_000
  test "S3 with slots to spare, slotted steps overlap", %{tmp_dir: dir} do
    refute in_sequence?(lines(dir, 4, 4))
  end

  @tag scenario: "testing/FR-1115/S4"
  test "S4 a failing step beside the suites fails the gate and is reported" do
    test = self()

    steps =
      for step <- gate(["compile"], []),
          do:
            if(step.name == "text",
              do: step(test, "text", needs: ["compile"], fail: true),
              else: %{step | run: fn _ -> :ok end}
            )

    results = Gates.run(steps)
    by_name = Map.new(results, &{&1.step.name, &1})

    assert %Result{status: :failed} = by_name["text"]
    assert %Result{status: :ok} = by_name["affected"]
    assert %Result{status: :blocked, blocked_by: ["text"]} = by_name["package_repeat"]
    assert Gates.summary(results) =~ ~r/text\s+FAILED.*edit the text file/

    error = assert_raise Mix.Error, fn -> Gates.report("prepush", results) end
    assert error.message =~ "text"
  end

  @tag scenario: "testing/FR-1115/S2"
  test "S2 gates.check accepts a suites step's edge and the table names its needs" do
    steps = gate(["compile", "format"], [])
    lists = %{precommit: [hd(steps)], prepush: steps}
    assert Gatehouse.Table.check(lists) == :ok

    plain = for step <- steps, do: %{step | suites: false}
    assert {:error, problems} = Gatehouse.Table.check(%{lists | prepush: plain})
    assert Enum.any?(problems, &(&1 =~ "prepush step `affected` needs `format`"))

    sections = [{:precommit, :steps, "p"}, {:prepush, :steps, "q"}]
    assert Gatehouse.Table.table(lists, sections) =~ "| `compile`, `format` |"
  end
end
