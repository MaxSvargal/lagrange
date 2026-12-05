defmodule Gatehouse.GatesHeavyRungTest do
  use ExUnit.Case, async: true

  # protects: gates/FR-059, a heavy rung is enqueue plus wait

  import Gatehouse.HeavyQueueFixture

  alias Gatehouse.Seat

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  # A product whose `mix prepush` runs `script` and exits with its status,
  # as the queued run of the door's ticket runs it.
  defp product(context, script) do
    File.write!(Path.join(context.dir, "mix.exs"), """
    defmodule Fixture.MixProject do
      use Mix.Project

      def project do
        [
          app: :fixture,
          version: "0.1.0",
          aliases: [
            prepush: fn _ ->
              {_, status} = System.cmd("/bin/bash", ["-c", #{inspect(script)}], into: IO.stream())
              if status != 0, do: exit({:shutdown, status})
            end
          ]
        ]
      end
    end
    """)

    context
  end

  defp code_path, do: Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

  # The first command of the rung's alias, `mix gatehouse.door RUNG`, then a
  # line the alias's next command would print.
  defp door_script(context, args) do
    """
    Application.ensure_all_started(:mix)
    Gatehouse.Config.put_override(:root, #{inspect(context.dir)})
    Mix.Tasks.Gatehouse.Door.run(#{inspect(args)})
    IO.puts("next command in \#{System.get_env("GATEHOUSE_SEAT_HELD")}")
    """
  end

  defp door(context, args) do
    System.cmd("elixir", code_path() ++ ["-e", door_script(context, args)],
      cd: context.dir,
      env: Gatehouse.Tests.ChildEnv.env(context.env),
      stderr_to_stdout: true
    )
  end

  defp door_port(context, args) do
    port =
      Port.open({:spawn_executable, System.find_executable("elixir")}, [
        :binary,
        :exit_status,
        :stderr_to_stdout,
        {:line, 4096},
        {:args, code_path() ++ ["-e", door_script(context, args)]},
        {:cd, context.dir},
        {:env,
         Enum.map(context.env, fn {k, v} -> {~c"#{k}", if(v, do: ~c"#{v}", else: false)} end)}
      ])

    {:os_pid, pid} = Port.info(port, :os_pid)
    on_exit(fn -> kill(pid) end)
    %{port: port, pid: pid}
  end

  defp queued_id(%{port: port} = door) do
    receive do
      {^port, {:data, {:eol, line}}} ->
        case Regex.run(~r/^heavy run (\S+): queued/, line) do
          [_, id] -> id
          nil -> queued_id(door)
        end

      {^port, {:exit_status, status}} ->
        flunk("the door exited #{status} before queuing")
    after
      120_000 -> flunk("the door queued nothing")
    end
  end

  defp await_exit(%{port: port}) do
    receive do
      {^port, {:exit_status, status}} -> status
    after
      120_000 -> flunk("the door did not exit")
    end
  end

  # The directory the door's beam loads from, standing for the archives
  # directory the door checks it was installed under.
  defp archives,
    do:
      Mix.Tasks.Gatehouse.Door
      |> :code.which()
      |> to_string()
      |> Path.dirname()
      |> Path.dirname()
      |> Path.dirname()

  defp ids(context),
    do:
      context.queue
      |> Path.join("*.json")
      |> Path.wildcard()
      |> Enum.map(&Path.basename(&1, ".json"))

  @tag scenario: "gates/FR-059/S1"
  test "gates/FR-059/S1 a heavy rung's door enqueues, waits and ends with the run's verdict",
       %{tmp_dir: dir} do
    context = queue(dir)

    for code <- [0, 3] do
      product(context, "echo prepush-ran; exit #{code}")
      {output, status} = door(context, ["prepush", "--kind", "heavy"])

      assert [_, id] = Regex.run(~r/heavy run (\S+): queued/, output)
      assert output =~ "prepush-ran"
      refute output =~ "next command"
      assert %{"state" => "ended", "exit" => ^code} = ticket(context, id)

      {enqueued, 0} = heavy(context, ["enqueue", "--", "mix", "prepush"])
      other = enqueued |> String.split("\n", trim: true) |> List.last() |> String.trim()
      {_, other_status} = heavy(context, ["wait", other])
      assert {status, other_status} == {code, code}
    end
  end

  @tag scenario: "gates/FR-059/S2"
  test "gates/FR-059/S2 a door stopped by SIGTERM leaves its ticket queued for a later wait",
       %{tmp_dir: dir} do
    context = dir |> queue() |> product("echo r2-ran; exit 4")
    enqueue(context, "H")
    holder = assert_started("H")

    caller = door_port(context, ["prepush", "--kind", "heavy"])
    r2 = queued_id(caller)
    System.cmd("kill", ["-TERM", to_string(caller.pid)])
    assert await_exit(caller) == 143

    assert %{"state" => "queued"} = ticket(context, r2)
    release(holder)

    {output, status} = heavy(context, ["wait", r2])
    assert status == 4, output
    assert output =~ "r2-ran"
  end

  @tag scenario: "gates/FR-059/S3"
  test "gates/FR-059/S3 a light rung starts at once beside a heavy holder and makes no ticket",
       %{tmp_dir: dir} do
    context = queue(dir)

    seat = %{state: Path.join(dir, "gatehouse"), port: Gatehouse.Ports.free_block(12) + 11}
    seat = Map.merge(seat, %{shares: 8, light_shares: 2, cpus: 8, memory_gb: 64})
    File.mkdir_p!(Path.join(dir, ".git/gatehouse"))
    File.write!(Path.join(dir, ".git/gatehouse/config.json"), JSON.encode!(%{seat: seat}))
    opts = Map.to_list(seat)

    heavy_holder = Seat.request("prepush", :heavy, opts ++ [worktree: "/other", cpu: 8])
    {:ok, held} = Seat.ask(heavy_holder, opts)

    context = Map.update!(context, :env, &[{"MIX_ARCHIVES", archives()} | &1])
    {output, 0} = door(context, ["precommit", "--kind", "light"])

    assert output =~ ~r/^next command in \d+:/m
    assert ids(context) == []
    Seat.release(held)
  end
end
