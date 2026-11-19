defmodule Gatehouse.HeavySeatHolderTest do
  use ExUnit.Case, async: true

  # protects: testing/FR-1417, a seat record names its account and repo;
  # testing/FR-1414, a queued run waiting on a held seat names the holder;
  # testing/FR-1415, status lists every held seat

  import Gatehouse.HeavyQueueFixture, only: [queue: 1, kill: 1]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  @prelude """
  Application.ensure_all_started(:mix)
  Gatehouse.Config.put_override(:docker_free_bytes, {:ok, 1_000_000_000_000})
  Code.ensure_loaded!(Gatehouse.HeavyRun)
  """

  defp code_path, do: Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

  # A holder in its own OS process: it takes the seat through `hold/3` in
  # `cd`, prints `in` and holds until the test writes a line or exits.
  defp holder(context, label, cd \\ nil) do
    script = """
    Gatehouse.HeavyRun.hold(#{inspect(label)}, fn ->
      IO.puts("in")
      IO.gets("")
    end)
    """

    port =
      Port.open({:spawn_executable, System.find_executable("elixir")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        {:line, 4096},
        {:args, code_path() ++ ["-e", @prelude <> script]},
        {:cd, cd || context.dir},
        {:env, charlists(context.env)}
      ])

    {:os_pid, pid} = Port.info(port, :os_pid)
    on_exit(fn -> kill(pid) end)
    %{port: port, pid: pid}
  end

  defp charlists(env) do
    Enum.map(env, fn
      {name, nil} -> {to_charlist(name), false}
      {name, value} -> {to_charlist(name), to_charlist(value)}
    end)
  end

  defp heard(%{port: port} = beam, text) do
    receive do
      {^port, {:data, {:eol, line}}} ->
        if line =~ text, do: line, else: heard(beam, text)

      {^port, {:exit_status, status}} ->
        flunk("exited #{status} before saying #{text}")
    after
      120_000 -> flunk("nothing said #{text}")
    end
  end

  defp let_go(%{port: port}), do: Port.command(port, "\n")

  defp seat_port(context),
    do: context.env |> List.keyfind("GATEHOUSE_HEAVY_PORT", 0) |> elem(1) |> String.to_integer()

  defp record(context, port),
    do: context.dir |> Path.join("gatehouse/heavy-#{port}") |> File.read!() |> JSON.decode!()

  defp account do
    case System.get_env("USER") do
      nil -> "whoami" |> System.cmd([]) |> elem(0) |> String.trim()
      user -> user
    end
  end

  describe "testing/FR-1417/S1" do
    @describetag scenario: "testing/FR-1417/S1"

    test "the record and the waiter name the holder's account and repo", %{tmp_dir: dir} do
      context = queue(dir)
      sub = Path.join(dir, "packages/sub")
      File.mkdir_p!(sub)

      first = holder(context, "mix prepush", sub)
      heard(first, "in")

      assert %{"account" => account, "repo" => repo, "dir" => ^sub} =
               record(context, seat_port(context))

      assert account == account()
      assert repo == dir

      waiter = holder(context, "mix test.lanes")
      line = heard(waiter, "is waiting for")
      assert line =~ "mix prepush (pid #{first.pid}, #{account} #{dir}, in #{sub}", line

      let_go(first)
      heard(waiter, "in")
      let_go(waiter)
    end
  end
end
