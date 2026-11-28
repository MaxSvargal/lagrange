defmodule Gatehouse.HeavyAbandonTest do
  use ExUnit.Case, async: true

  # protects: testing/FR-1410, a queued run nobody waits on leaves the queue

  import Gatehouse.HeavyQueueFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  defp abandoning(dir, grace) do
    context = queue(dir)

    File.write!(
      Path.join(dir, ".gatehouse.exs"),
      "[heavy_run: [docker_free_floor: 0], heavy: [abandon_after_s: #{inspect(grace)}]]\n"
    )

    context
  end

  # `mix gatehouse.heavy -- CMD` as its own OS process; returns its ticket id
  # once it waits on it. It joins the ticket's waiters in the pass right after
  # printing `queued`, under the queue lock that `status` takes after booting a
  # VM of its own.
  defp client(context, name, opts \\ []) do
    script = """
    Application.ensure_all_started(:mix)
    Gatehouse.Config.put_override(:root, #{inspect(context.dir)})
    Mix.Tasks.Gatehouse.Heavy.run(["--", "/bin/bash", "-c", #{inspect(script(context, name, opts))}])
    """

    code_path = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

    port =
      Port.open({:spawn_executable, System.find_executable("elixir")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        {:line, 4096},
        {:args, code_path ++ ["-e", script]},
        {:cd, context.dir},
        {:env,
         Enum.map(context.env, fn {k, v} -> {~c"#{k}", if(v, do: ~c"#{v}", else: false)} end)}
      ])

    {:os_pid, pid} = Port.info(port, :os_pid)
    on_exit(fn -> kill(pid) end)
    id = queued_id(port)
    {_status, 0} = heavy(context, ["status"])
    assert waiter_pids(context, id) != [], "#{name} never waited"
    id
  end

  defp queued_id(port) do
    receive do
      {^port, {:data, {:eol, line}}} ->
        case Regex.run(~r/heavy run (\S+): queued/, line) do
          [_, id] -> id
          nil -> queued_id(port)
        end

      {^port, {:exit_status, status}} ->
        flunk("the client exited #{status} before queueing")
    after
      120_000 -> flunk("the client never queued")
    end
  end

  defp waiter_pids(context, id),
    do: for(waiter <- ticket(context, id)["waiters"] || [], do: waiter["pid"])

  defp kill_waiters(context, id), do: for(pid <- waiter_pids(context, id), do: kill(pid))

  # `mix gatehouse.heavy wait ID` as its own OS process, booted and held until
  # `release_waiter/1`. A VM boot on a loaded host takes without bound, so a
  # waiter booted after the grace began could join past it; the held one joins
  # as soon as it is released, which the test does right after the pass.
  defp boot_waiter(context, id) do
    script = """
    Application.ensure_all_started(:mix)
    Gatehouse.Config.put_override(:root, #{inspect(context.dir)})
    IO.puts("booted")
    IO.gets("")
    Mix.Tasks.Gatehouse.Heavy.run(["wait", #{inspect(id)}])
    """

    code_path = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

    port =
      Port.open({:spawn_executable, System.find_executable("elixir")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        {:args, code_path ++ ["-e", script]},
        {:cd, context.dir},
        {:env,
         Enum.map(context.env, fn {k, v} -> {~c"#{k}", if(v, do: ~c"#{v}", else: false)} end)}
      ])

    {:os_pid, pid} = Port.info(port, :os_pid)
    on_exit(fn -> kill(pid) end)
    {port, boot(port, "")}
  end

  defp release_waiter({port, _output}), do: Port.command(port, "go\n")

  defp await_waiter({port, output}) do
    receive do
      {^port, {:data, data}} -> await_waiter({port, output <> data})
      {^port, {:exit_status, status}} -> {output, status}
    after
      120_000 -> flunk("the waiter never ended")
    end
  end

  defp boot(port, output) do
    if output =~ "booted\n" do
      output
    else
      receive do
        {^port, {:data, data}} -> boot(port, output <> data)
        {^port, {:exit_status, status}} -> flunk("the waiter exited #{status} before booting")
      after
        120_000 -> flunk("the waiter never booted")
      end
    end
  end

  defp log(context, id), do: File.read!(Path.join(context.queue, "#{id}.log"))

  describe "testing/FR-1410/S1" do
    @describetag scenario: "testing/FR-1410/S1"

    test "a killed client's ticket is cancelled", %{tmp_dir: dir} do
      context = abandoning(dir, 2)
      enqueue(context, "H")
      holder = assert_started("H")

      a = client(context, "A")
      b = client(context, "B")
      kill_waiters(context, a)
      # A pass takes the dead waiter out; the grace of 2 s runs from then.
      {_status, 0} = heavy(context, ["status"])
      refute_started(3_000)
      {_status, 0} = heavy(context, ["status"])

      assert ticket(context, a)["state"] == "ended"
      assert log(context, a) =~ "abandoned: no live waiter within 2 s"

      release(holder)
      release(assert_started("B"))
      assert {_output, 0} = heavy(context, ["wait", b])
      refute File.exists?(Path.join(context.dir, "pid-A"))
      assert ticket(context, a)["admitted"] == nil
    end
  end

  describe "testing/FR-1410/S2" do
    @describetag scenario: "testing/FR-1410/S2"

    test "a wait inside the grace keeps the place", %{tmp_dir: dir} do
      context = abandoning(dir, 6)
      enqueue(context, "H")
      holder = assert_started("H")

      a = client(context, "A", exit: 3, hold: false)
      held = boot_waiter(context, a)
      kill_waiters(context, a)
      {_status, 0} = heavy(context, ["status"])
      refute_started(2_000)

      # Past the grace counted from that pass: only the new waiter keeps A.
      release_waiter(held)
      refute_started(6_000)
      {_status, 0} = heavy(context, ["status"])
      assert waiter_pids(context, a) != []
      assert ticket(context, a)["state"] == "queued"

      release(holder)
      assert_started("A")
      assert {_output, 3} = await_waiter(held)
    end
  end

  describe "testing/FR-1410/S3" do
    @describetag scenario: "testing/FR-1410/S3"

    test "an enqueue alone stays", %{tmp_dir: dir} do
      context = abandoning(dir, 2)
      enqueue(context, "H")
      holder = assert_started("H")

      c = enqueue(context, "C")
      refute_started(5_000)
      {status, 0} = heavy(context, ["status"])

      assert ticket(context, c)["state"] == "queued"
      assert status =~ ~r/#{c} .*never waited on/
      release(holder)
    end
  end

  describe "testing/FR-1410/S4" do
    @describetag scenario: "testing/FR-1410/S4"

    test "a running ticket outlives its waiter", %{tmp_dir: dir} do
      context = abandoning(dir, 2)
      a = client(context, "A", exit: 4)
      socket = assert_started("A")
      kill_waiters(context, a)

      refute_started(5_000)
      assert ticket(context, a)["state"] == "running"

      release(socket)
      assert {_output, 4} = heavy(context, ["wait", a])
      assert ticket(context, a)["exit"] == 4
    end
  end

  describe "testing/FR-1410/S5" do
    @describetag scenario: "testing/FR-1410/S5"

    test "a reused pid is not a waiter", %{tmp_dir: dir} do
      context = abandoning(dir, 2)

      # A live pid, this test's BEAM, recorded with another start time.
      id =
        put_ticket(context, "queued", "prepush", 10, %{
          "waited" => true,
          "abandon_after_s" => 2,
          "waiters" => [%{"pid" => System.pid(), "started" => "Thu Jan  1 00:00:00 1970"}]
        })

      # This pass takes the waiter for gone; the grace runs from then.
      {status, 0} = heavy(context, ["status"])
      refute status =~ "waiters: #{System.pid()}"
      assert ticket(context, id)["state"] == "queued"

      refute_started(3_000)
      {_status, 0} = heavy(context, ["status"])
      assert ticket(context, id)["state"] == "ended"

      assert log(context, id) =~ "abandoned: no live waiter within 2 s"
    end

    test "status names a live waiter", %{tmp_dir: dir} do
      context = abandoning(dir, 2)
      enqueue(context, "H")
      holder = assert_started("H")

      a = client(context, "A")
      [pid] = waiter_pids(context, a)
      {status, 0} = heavy(context, ["status"])
      assert status =~ ~r/#{a} .*waiters: #{pid}/
      release(holder)
    end
  end
end
