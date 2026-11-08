defmodule Gatehouse.GatesBesideTest do
  use ExUnit.Case, async: true

  alias Gatehouse.{Gates, Result, Step}

  @moduletag :tmp_dir

  defp step(test, name, opts \\ []) do
    {hold?, opts} = Keyword.pop(opts, :hold, false)
    {fail?, opts} = Keyword.pop(opts, :fail, false)

    run = fn _argv ->
      send(test, {:started, name, self()})
      if hold?, do: receive(do: (:release -> :ok))
      send(test, {:ended, name})
      if fail?, do: {:error, "#{name} failed on purpose"}, else: :ok
    end

    struct!(Step, [name: name, run: run, fix: {:edit, "the #{name} file"}] ++ opts)
  end

  defp gate(suites_needs, held) do
    test = self()

    [
      step(test, "compile"),
      step(test, "format", needs: ["compile"], hold: "format" in held),
      step(test, "text", needs: ["compile"], after: [], hold: "text" in held),
      step(test, "affected", needs: suites_needs, after: [], suites: true, hold: true),
      step(test, "package_repeat", needs: ["compile", "format", "text"], after: ["affected"])
    ]
  end

  @tag scenario: "testing/FR-1115/S1"
  test "S1 the steps the suites do not read run while the suites run" do
    steps = gate(["compile"], [])
    task = Task.async(fn -> Gates.run(steps) end)

    assert_receive {:started, "affected", suites}, 5_000
    assert_receive {:ended, "format"}, 5_000
    assert_receive {:ended, "text"}, 5_000
    refute_receive {:started, "package_repeat", _}, 100

    send(suites, :release)
    assert_receive {:started, "package_repeat", _}, 5_000

    results = Task.await(task)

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

    assert_receive {:started, "format", format}, 5_000
    assert_receive {:started, "text", text}, 5_000
    refute_receive {:started, "affected", _}, 100

    send(format, :release)
    assert_receive {:started, "affected", suites}, 5_000
    refute_received {:ended, "text"}

    send(text, :release)
    send(suites, :release)
    assert Enum.all?(Task.await(task), &(&1.status == :ok))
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

  defp free_ports(count) do
    {:ok, probe} = :gen_tcp.listen(0, ip: {127, 0, 0, 1})
    {:ok, first} = :inet.port(probe)
    :gen_tcp.close(probe)
    taken = for port <- first..(first + count - 1), do: :gen_tcp.listen(port, ip: {127, 0, 0, 1})
    for {:ok, socket} <- taken, do: :gen_tcp.close(socket)
    if Enum.all?(taken, &match?({:ok, _}, &1)), do: first, else: free_ports(count)
  end

  defp lines(dir, units, slots) do
    env = [
      {"GATEHOUSE_HEAVY_PORT", Integer.to_string(free_ports(slots + 2))},
      {"GATEHOUSE_MACHINE_SLOTS", Integer.to_string(slots)},
      {"GATEHOUSE_MACHINE_SLOT", nil},
      {"GATEHOUSE_HEAVY_RUN", nil},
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
