defmodule Gatehouse.HeavyOrderTest do
  # Sync: each test holds a loopback port it found by closing a probe.
  use ExUnit.Case, async: false

  # protects: testing/FR-1277, a gate run waiting for a seat is served in arrival
  # order, however fast it retries, and a dead waiter leaves the queue

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 120_000

  @prelude """
  Application.ensure_all_started(:mix)
  Gatehouse.Config.put_override(:docker_free_bytes, {:ok, 1_000_000_000_000})
  Gatehouse.Config.put_override(:disk_free_bytes, 1_000_000_000_000)
  """

  @booted ~s|Code.ensure_loaded!(Gatehouse.HeavyRun)\nIO.puts("booted")\n|

  setup %{tmp_dir: dir} do
    port = Gatehouse.Ports.free_block(4) + 2
    {_, 0} = System.cmd("git", ~w(init -q), cd: dir)
    File.write!(Path.join(dir, ".git/info/exclude"), "*\n")

    env = [
      {~c"GATEHOUSE_HEAVY_PORT", to_charlist(port)},
      {~c"XDG_STATE_HOME", to_charlist(dir)},
      {~c"GATEHOUSE_HEAVY_RUN", false},
      {~c"GATEHOUSE_HOST_HEAVY_RUNS", ~c"0"},
      {~c"GATEHOUSE_HEAVY_RUNS", false},
      {~c"GATEHOUSE_HEAVY_WAIT_MS", false}
    ]

    {:ok, env: env, dir: dir}
  end

  defp code_path, do: Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

  # `retry_ms` is how often the run retries for the seat: a small one is the
  # run that would win a race for a freed seat.
  defp run(context, label, retry_ms) do
    script = """
    #{@prelude}#{@booted}
    Gatehouse.HeavyRun.hold(#{inspect(label)}, fn ->
      IO.puts("in")
      IO.gets("")
    end, sleep: fn _ ->
      receive do
      after
        #{retry_ms} -> :ok
      end
    end)
    """

    port =
      Port.open({:spawn_executable, System.find_executable("elixir")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        {:line, 4096},
        {:args, code_path() ++ ["-e", script]},
        {:cd, context.dir},
        {:env, context.env}
      ])

    {:os_pid, pid} = Port.info(port, :os_pid)
    on_exit(fn -> System.cmd("kill", ["-9", to_string(pid)], stderr_to_stdout: true) end)
    heard(%{port: port}, "booted")
    %{port: port, pid: pid}
  end

  defp heard(%{port: port} = beam, text) do
    receive do
      {^port, {:data, {:eol, line}}} ->
        if line =~ text, do: line, else: heard(beam, text)

      {^port, {:exit_status, status}} ->
        flunk("exited #{status} before saying #{text}")
    after
      60_000 -> flunk("nothing said #{text}")
    end
  end

  # The run is in the queue once it says it waits.
  defp waiting(context, label, retry_ms) do
    waiter = run(context, label, retry_ms)
    heard(waiter, "is waiting for")
    waiter
  end

  defp release(%{port: port}), do: Port.command(port, "\n")

  defp assert_in(%{port: port}, timeout \\ 30_000),
    do: assert_receive({^port, {:data, {:eol, "in"}}}, timeout)

  defp refute_in(%{port: port}, wait), do: refute_receive({^port, {:data, {:eol, "in"}}}, wait)

  defp kill(%{pid: pid}), do: System.cmd("kill", ["-9", to_string(pid)])

  describe "testing/FR-1277/S1" do
    @tag subject: "testing/FR-1277/S1"
    test "testing/FR-1277/S1 runs take the seat in the order they began to wait", context do
      holder = run(context, "holder", 1_000)
      assert_in(holder)

      a = waiting(context, "a", 300)
      b = waiting(context, "b", 300)
      c = waiting(context, "c", 20)

      release(holder)
      assert_in(a)
      refute_in(b, 1_500)
      refute_in(c, 100)

      release(a)
      assert_in(b)
      refute_in(c, 1_500)

      release(b)
      assert_in(c)
      release(c)
    end
  end

  describe "testing/FR-1277/S2" do
    @tag subject: "testing/FR-1277/S2"
    test "testing/FR-1277/S2 a waiter keeps its place when the holder is killed", context do
      holder = run(context, "holder", 1_000)
      assert_in(holder)

      a = waiting(context, "a", 300)
      b = waiting(context, "b", 300)
      d = waiting(context, "d", 20)

      kill(holder)
      assert_in(a)
      refute_in(b, 1_500)
      refute_in(d, 100)

      release(a)
      assert_in(b)
      refute_in(d, 1_500)

      release(b)
      assert_in(d)
      release(d)
    end
  end

  describe "testing/FR-1277/S3" do
    @tag subject: "testing/FR-1277/S3"
    test "testing/FR-1277/S3 a dead waiter does not hold up the one behind it", context do
      holder = run(context, "holder", 1_000)
      assert_in(holder)

      a = waiting(context, "a", 300)
      b = waiting(context, "b", 300)

      kill(a)
      release(holder)
      assert_in(b, 5_000)
      release(b)
    end
  end
end
