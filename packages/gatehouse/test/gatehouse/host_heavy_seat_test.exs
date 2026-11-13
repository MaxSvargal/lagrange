defmodule Gatehouse.HostHeavySeatTest do
  # Sync: each test holds loopback ports it found by closing probes.
  use ExUnit.Case, async: false

  # protects: testing/FR-1231, heavy runs take turns across a host's products when the host declares a bound

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 120_000

  @prelude """
  Application.ensure_all_started(:mix)
  Gatehouse.Config.put_override(:docker_free_bytes, {:ok, 1_000_000_000_000})
  Code.ensure_loaded!(Gatehouse.HeavyRun)
  IO.puts("booted")
  """

  setup %{tmp_dir: dir} do
    host = Gatehouse.Ports.free_block(4) + 2

    env = [
      {"GATEHOUSE_HOST_HEAVY_PORT", Integer.to_string(host)},
      {"XDG_STATE_HOME", dir},
      {"GATEHOUSE_HEAVY_RUN", nil},
      {"GATEHOUSE_HEAVY_RUNS", nil},
      {"GATEHOUSE_HOST_HEAVY_RUNS", nil}
    ]

    {:ok, env: env, dir: dir, host: host}
  end

  defp product_port, do: Gatehouse.Ports.free_block(4) + 2

  defp code_path, do: Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

  # A run of one product: its own `GATEHOUSE_HEAVY_PORT`, holding its seats
  # until the test writes a line.
  defp run(context, label, product, bound) do
    script = """
    #{@prelude}
    Gatehouse.HeavyRun.hold(#{inspect(label)}, fn ->
      IO.puts("in")
      IO.gets("")
    end)
    """

    env =
      context.env ++
        [
          {"GATEHOUSE_HEAVY_PORT", Integer.to_string(product)},
          {"GATEHOUSE_HOST_HEAVY_RUNS", bound}
        ]

    port =
      Port.open({:spawn_executable, System.find_executable("elixir")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        {:line, 4096},
        {:args, code_path() ++ ["-e", script]},
        {:cd, context.dir},
        {:env, charlists(env)}
      ])

    {:os_pid, pid} = Port.info(port, :os_pid)
    on_exit(fn -> System.cmd("kill", ["-9", to_string(pid)], stderr_to_stdout: true) end)
    heard(%{port: port}, "booted")
    %{port: port, pid: pid}
  end

  defp charlists(env) do
    Enum.map(env, fn
      {name, nil} -> {to_charlist(name), false}
      {name, value} -> {to_charlist(name), to_charlist(value)}
    end)
  end

  defp release(%{port: port}), do: Port.command(port, "\n")

  defp assert_in(%{port: port}, timeout \\ 30_000),
    do: assert_receive({^port, {:data, {:eol, "in"}}}, timeout)

  defp refute_in(%{port: port}, wait), do: refute_receive({^port, {:data, {:eol, "in"}}}, wait)

  defp heard(%{port: port} = beam, text) do
    receive do
      {^port, {:data, {:eol, line}}} ->
        if line =~ text, do: line, else: heard(beam, text)

      {^port, {:exit_status, status}} ->
        flunk("exited #{status} before saying #{text}")
    after
      30_000 -> flunk("nothing said #{text}")
    end
  end

  describe "testing/FR-1231/S1" do
    @describetag scenario: "testing/FR-1231/S1"

    test "a second product's run waits for the one host seat and names its holder", context do
      first = run(context, "lagrange prepush", product_port(), "1")
      assert_in(first)

      second = run(context, "resher prepush", product_port(), "1")
      line = heard(second, "is waiting for")
      assert line =~ "resher prepush is waiting for lagrange prepush"
      assert line =~ "pid #{first.pid}"
      refute_in(second, 1_500)

      release(first)
      assert_in(second)
      release(second)
    end

    test "a run waiting for its own product's seat holds no host seat", context do
      shared = product_port()
      first = run(context, "first", shared, "2")
      assert_in(first)

      same_product = run(context, "same product", shared, "2")
      heard(same_product, "is waiting for")

      other_product = run(context, "other product", product_port(), "2")
      assert_in(other_product)

      release(first)
      assert_in(same_product)
      release(same_product)
      release(other_product)
    end
  end

  describe "testing/FR-1231/S2" do
    @describetag scenario: "testing/FR-1231/S2"

    test "with no bound declared two products' runs run at once", context do
      for bound <- [nil, "0", "x"] do
        first = run(context, "first", product_port(), bound)
        second = run(context, "second", product_port(), bound)
        assert_in(first)
        assert_in(second)
        release(first)
        release(second)
      end
    end
  end

  describe "testing/FR-1231/S3" do
    @describetag scenario: "testing/FR-1231/S3"

    test "a holder killed while it holds the host seat frees it at once", context do
      killed = run(context, "killed", product_port(), "1")
      assert_in(killed)
      {_, 0} = System.cmd("kill", ["-9", to_string(killed.pid)])

      next = run(context, "next", product_port(), "1")
      assert_in(next, 5_000)
      release(next)
    end
  end
end
