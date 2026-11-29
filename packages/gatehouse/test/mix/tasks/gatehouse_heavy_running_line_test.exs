defmodule Mix.Tasks.Gatehouse.HeavyRunningLineTest do
  use ExUnit.Case, async: true

  # protects: deployment/FR-560, the queue names the admission of a run it held back

  import Gatehouse.HeavyQueueFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  @window 170_000

  describe "deployment/FR-560/S5" do
    @describetag scenario: "deployment/FR-560/S5"

    test "stderr names the run queued and then running, before any output of the command",
         %{tmp_dir: dir} do
      context = queue(dir)
      {port, id} = start(context, "A")

      assert_line(port, "heavy run #{id}: running")
      assert_line(port, "A-out")
      refute "heavy run #{id}: running" in drain(port)
    end

    test "a run held back behind a held seat is named running only once the seat frees",
         %{tmp_dir: dir} do
      context = queue(dir)
      enqueue(context, "H")
      holder = assert_started("H")

      {port, id} = start(context, "A")
      refute_line(port, "heavy run #{id}: running", 3_000)

      release(holder)
      assert_line(port, "heavy run #{id}: running")
      assert_line(port, "A-out")
      drain(port)
    end
  end

  # `mix gatehouse.heavy -- CMD` with its output read line by line as it comes,
  # so the test sees when each line appears; returns the port and the run id.
  defp start(context, name) do
    script = """
    Application.ensure_all_started(:mix)
    Gatehouse.Config.put_override(:root, #{inspect(context.dir)})
    Mix.Tasks.Gatehouse.Heavy.run(#{inspect(["--", "/bin/bash", "-c", script(context, name, hold: false)])})
    """

    args = Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)]) ++ ["-e", script]
    env = for {k, v} <- context.env, do: {to_charlist(k), if(v, do: to_charlist(v), else: false)}

    port =
      Port.open({:spawn_executable, System.find_executable("elixir")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        line: 4096,
        args: args,
        env: env,
        cd: context.dir
      ])

    id = queued_id(port)
    {port, id}
  end

  defp queued_id(port) do
    receive do
      {^port, {:data, {:eol, "heavy run " <> rest}}} ->
        case String.split(rest, ": queued") do
          [id, ""] -> id
          _ -> queued_id(port)
        end

      {^port, {:data, _}} ->
        queued_id(port)

      {^port, {:exit_status, status}} ->
        flunk("mix gatehouse.heavy ended #{status} before it queued a run")
    after
      @window -> flunk("no `queued` line")
    end
  end

  defp assert_line(port, wanted) do
    receive do
      {^port, {:data, {:eol, ^wanted}}} ->
        :ok

      {^port, {:data, {:eol, "A-out"}}} ->
        flunk("the command printed before #{inspect(wanted)}")

      {^port, {:data, _}} ->
        assert_line(port, wanted)

      {^port, {:exit_status, status}} ->
        flunk("mix gatehouse.heavy ended #{status} without #{inspect(wanted)}")
    after
      @window -> flunk("no #{inspect(wanted)}")
    end
  end

  defp refute_line(port, unwanted, timeout) do
    deadline = System.monotonic_time(:millisecond) + timeout
    refute_until(port, unwanted, deadline)
  end

  defp refute_until(port, unwanted, deadline) do
    left = max(deadline - System.monotonic_time(:millisecond), 0)

    receive do
      {^port, {:data, {:eol, ^unwanted}}} -> flunk("#{inspect(unwanted)} while the seat is held")
      {^port, {:data, _}} -> refute_until(port, unwanted, deadline)
    after
      left -> :ok
    end
  end

  # The rest of the output until the task ends 0, every line kept.
  defp drain(port, acc \\ []) do
    receive do
      {^port, {:data, {:eol, line}}} -> drain(port, [line | acc])
      {^port, {:data, {:noeol, line}}} -> drain(port, [line | acc])
      {^port, {:exit_status, 0}} -> Enum.reverse(acc)
      {^port, {:exit_status, status}} -> flunk("mix gatehouse.heavy ended #{status}")
    after
      @window -> flunk("mix gatehouse.heavy did not end")
    end
  end
end
