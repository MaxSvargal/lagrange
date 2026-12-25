defmodule Gatehouse.CeilingTest do
  use ExUnit.Case, async: true

  alias Gatehouse.{Capped, Ceiling}

  @gb 1024 * 1024 * 1024

  defp vm(code, env \\ []) do
    pa = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

    System.cmd(System.find_executable("elixir"), pa ++ ["-e", code],
      env: [{"GATEHOUSE_VM_CEILING", nil}, {"GATEHOUSE_HEAP_CAP", nil} | env],
      stderr_to_stdout: true
    )
  end

  @tag scenario: "verification/FR-1179/S1"
  test "a VM growing past its ceiling halts, naming the ceiling, the total and its largest process" do
    {out, status} =
      vm("""
      Gatehouse.Ceiling.start(ceiling: :erlang.memory(:total) + 200 * 1024 * 1024)
      spawn(fn ->
        Process.set_label(:runaway)
        list = Enum.to_list(1..30_000_000)
        receive do: (:stop -> length(list))
      end)
      receive do
        :stop -> :ok
      after
        10_000 -> IO.puts("missed")
      end
      """)

    assert status == 137
    refute out =~ "missed"
    assert out =~ ~r/holds \d+ MB, over its ceiling of \d+ MB \(GATEHOUSE_VM_CEILING\)/
    assert out =~ ~r/largest: #PID<[\d.]+> \d+ MB :runaway/
    assert out =~ ~r/processes \d+ MB, binary \d+ MB, ets \d+ MB/
  end

  @tag scenario: "verification/FR-1179/S2"
  test "a VM under its ceiling runs on untouched" do
    {out, status} =
      vm("""
      Gatehouse.Ceiling.start()
      receive do
        :stop -> :ok
      after
        1_200 -> IO.puts("still here")
      end
      """)

    assert {status, out} == {0, "still here\n"}
  end

  @tag scenario: "verification/FR-1179/S3"
  test "with the heap cap one runaway process is killed and the VM goes on" do
    {out, status} =
      vm(
        """
        defmodule Seen do
          def log(event, %{config: %{to: to}}), do: send(to, {:logged, event.msg})
        end
        :logger.add_handler(:seen, Seen, %{config: %{to: self()}})
        Gatehouse.Ceiling.start(heap: true)
        {pid, ref} = spawn_monitor(fn -> length(Enum.to_list(1..20_000_000)) end)
        receive do
          {:DOWN, ^ref, :process, ^pid, reason} -> IO.puts("down " <> inspect(reason))
        end
        receive do
          {:logged, {format, [^pid | _]}} -> IO.puts(format)
        after
          5_000 -> IO.puts("no report")
        end
        IO.puts("vm alive")
        """,
        [{"GATEHOUSE_HEAP_CAP", "64"}]
      )

    assert status == 0
    assert out =~ "maximum heap size reached"
    assert out =~ "down :killed"
    assert out =~ "vm alive"
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag scenario: "verification/FR-1179/S6"
  test "without GATEHOUSE_VM_CEILING the ceiling is a quarter of the seat's share, not of the host's RAM",
       %{tmp_dir: root} do
    group = "/user.slice/lagrange-runs.slice/lagrange-lane-gate-lagrange-6.scope"

    for {rel, body} <- [
          {"proc/self/cgroup", "0::#{group}\n"},
          {"proc/meminfo", "MemTotal: #{div(64 * @gb, 1024)} kB\n"},
          {"sys/fs/cgroup/user.slice/lagrange-runs.slice/memory.max", "#{8 * @gb}\n"},
          {"sys/fs/cgroup#{group}/memory.max", "max\n"}
        ] do
      File.mkdir_p!(Path.dirname(Path.join(root, rel)))
      File.write!(Path.join(root, rel), body)
    end

    assert Gatehouse.Budget.share(root) == 8 * @gb
    assert Ceiling.ceiling(root) == 2 * @gb
  end

  @tag scenario: "verification/FR-1179/S4"
  test "GATEHOUSE_VM_CEILING sets the ceiling in MB, else the smaller of 8 GB and a quarter of RAM" do
    assert Ceiling.default(36 * @gb) == 8 * @gb
    assert Ceiling.default(16 * @gb) == 4 * @gb
    assert Ceiling.default(nil) == 8 * @gb

    assert {"4294967296\n", 0} =
             vm("IO.puts(Gatehouse.Ceiling.ceiling())", [{"GATEHOUSE_VM_CEILING", "4096"}])

    {out, status} =
      vm(
        "Gatehouse.Ceiling.start(); IO.puts(:missed)",
        [{"GATEHOUSE_VM_CEILING", "1"}]
      )

    assert status == 137
    refute out =~ "missed"
    assert out =~ "over its ceiling of 1 MB (GATEHOUSE_VM_CEILING)"
  end

  @tag scenario: "verification/FR-1179/S5"
  test "the test bootstrap and the gate runner start the watchdog" do
    assert is_pid(Process.whereis(Ceiling))
    words = div(Capped.cap(:step), :erlang.system_info(:wordsize))
    assert %{size: ^words, kill: true} = :erlang.system_info(:max_heap_size)

    {out, status} =
      vm("Mix.Tasks.Gatehouse.Run.run([]); IO.puts(:missed)", [{"GATEHOUSE_VM_CEILING", "1"}])

    assert status == 137
    refute out =~ "missed"
    assert out =~ "over its ceiling of 1 MB"
  end

  # `greedy` grows over 64 processes, each far under the step's heap cap.
  @tag scenario: "verification/FR-10635/S1"
  test "a gate step that takes the VM over its ceiling is red and the steps after it run" do
    {out, status} =
      vm("""
      {:ok, _} = Application.ensure_all_started(:mix)
      defmodule Greedy do
        def hold(held) do
          receive do
          after
            20 -> hold([Enum.to_list(1..20_000) | held])
          end
        end
      end
      step = fn name, run ->
        %Gatehouse.Step{name: name, checks: name, command: name, fix: {:edit, name}, run: run}
      end
      Gatehouse.Ceiling.start(ceiling: :erlang.memory(:total) + 300 * 1024 * 1024)
      [
        step.("greedy", fn _ ->
          1..64
          |> Task.async_stream(fn _ -> Greedy.hold([]) end, max_concurrency: 64, timeout: :infinity)
          |> Stream.run()
        end),
        step.("later", fn _ -> :ok end)
      ]
      |> Gatehouse.Gates.run()
      |> Enum.each(&IO.puts("RESULT \#{&1.step.name} \#{&1.status} \#{&1.message}"))
      """)

    assert status == 0, out

    assert out =~
             ~r/^RESULT greedy failed killed: the VM held \d+ MB, past GATEHOUSE_VM_CEILING \(\d+ MB\)/m

    assert out =~ ~r/^RESULT later ok/m
  end
end
