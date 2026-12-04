defmodule Gatehouse.HeavySeatCountTest do
  use ExUnit.Case, async: true

  # protects: testing/FR-1526, every ticket of a queue admits on the seats the queue records,
  # whatever count its runner's environment names

  import Gatehouse.HeavyQueueFixture,
    only: [
      queue: 1,
      queue: 2,
      kill: 1,
      enqueue: 2,
      enqueue: 3,
      heavy: 2,
      refute_started: 1,
      assert_started: 1,
      release: 1
    ]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 180_000

  @prelude """
  Application.ensure_all_started(:mix)
  Gatehouse.Config.put_override(:docker_free_bytes, {:ok, 1_000_000_000_000})
  Code.ensure_loaded!(Gatehouse.HeavyRun)
  """

  defp code_path, do: Enum.flat_map(:code.get_path(), &["-pa", to_string(&1)])

  # A holder in its own OS process: it takes the first seat through `hold/3`
  # outside the queue, prints `in` and holds until the test writes a line or exits.
  defp holder(context, label) do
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
        {:cd, context.dir},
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

  # The context with `GATEHOUSE_HEAVY_RUNS` unset, as a runner a converge never reached.
  defp no_count(context),
    do: %{
      context
      | env: List.keystore(context.env, "GATEHOUSE_HEAVY_RUNS", 0, {"GATEHOUSE_HEAVY_RUNS", nil})
    }

  defp first_port(context),
    do: context.env |> List.keyfind("GATEHOUSE_HEAVY_PORT", 0) |> elem(1) |> String.to_integer()

  # The first `waiting:` line `status` prints, once the runner made a pass: its boot
  # takes longer than one poll on a loaded machine.
  defp waiting(context, tries \\ 30) do
    {status, 0} = heavy(context, ["status"])

    case Regex.run(~r/waiting: (.*)/, status) do
      [_, text] ->
        text

      nil when tries > 0 ->
        Process.sleep(1_000)
        waiting(context, tries - 1)

      nil ->
        flunk("no waiting line: " <> status)
    end
  end

  describe "testing/FR-1526/S1" do
    @describetag scenario: "testing/FR-1526/S1"

    test "a head started without the count takes the free seat", %{tmp_dir: dir} do
      context = queue(dir, 2)
      port = first_port(context)

      enqueue(context, "seed", hold: false)
      assert_started("seed")

      assert %{"count" => 2, "port" => ^port} =
               context.queue |> Path.join("seats.json") |> File.read!() |> JSON.decode!()

      bare = no_count(context)
      first = holder(bare, "mix prepush")
      heard(first, "in")

      enqueue(bare, "head")
      head = assert_started("head")
      assert File.exists?(Path.join(dir, "gatehouse/heavy-#{port - 2}"))

      enqueue(bare, "behind")
      refute_started(3_000)
      assert waiting(bare) =~ ~r/, 2 of 2 seats held$/

      assert %{"count" => 2} =
               context.queue |> Path.join("seats.json") |> File.read!() |> JSON.decode!()

      release(head)
      release(assert_started("behind"))
      let_go(first)
    end
  end

  describe "testing/FR-1526/S2" do
    @describetag scenario: "testing/FR-1526/S2"

    test "no record keeps one seat", %{tmp_dir: dir} do
      bare = dir |> queue() |> no_count()
      port = first_port(bare)

      first = holder(bare, "mix prepush")
      heard(first, "in")

      enqueue(bare, "A")
      refute_started(3_000)

      text = waiting(bare)

      assert text =~
               ~r/^seat #{port} held by mix prepush, pid #{first.pid}, .*, 1 of 1 seats held$/

      refute File.exists?(Path.join(bare.queue, "seats.json"))

      let_go(first)
      release(assert_started("A"))
    end
  end
end
