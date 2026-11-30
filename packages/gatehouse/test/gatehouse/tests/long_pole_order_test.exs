defmodule Gatehouse.Tests.LongPoleOrderTest do
  @moduledoc """
  The long poles of a step start first, after the items of rank 0
  (`testing/FR-1360`).
  """
  use ExUnit.Case, async: true
  # protects: testing/FR-1360: the item that bounds a step's wall time never starts late

  alias Gatehouse.Tests.{Lanes, Store}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Table do
    @behaviour Gatehouse.Tests.Lanes.Table

    @impl true
    def base_lanes, do: for(dir <- dirs(), do: {dir, dir, [], []})

    @impl true
    def split(_name), do: :partitioned

    @impl true
    def cases, do: 2

    def dirs, do: for(n <- 1..20, do: "d#{n}")
  end

  # The queue of `items` (`{seconds, rank}`, each one file of a directory of
  # its own, `d1` on) on `cap` lanes, as the items in their start order.
  defp queue(tmp, items, cap, settings \\ "") do
    {_root, lanes, named} = build(tmp, items, cap, settings)
    for {_name, dir, _args, _env} <- lanes, do: named[dir]
  end

  defp build(tmp, items, cap, settings) do
    root = Path.join(tmp, "proj#{System.unique_integer([:positive])}")
    File.mkdir_p!(root)

    File.write!(Path.join(root, ".gatehouse.exs"), """
    [tests: [sources: ["lib/**/*.ex"], tests: ["**/test/**/*_test.exs"], store: "pole-test-passes"#{settings}]]
    """)

    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    store = Store.default(root)
    named = Enum.zip(Table.dirs(), items)

    for {dir, {seconds, _rank}} <- named do
      File.mkdir_p!(Path.join([root, dir, "test"]))
      File.write!(Path.join(root, "#{dir}/test/a_test.exs"), "defmodule T do\nend\n")
      Store.record_duration(store, "#{dir}/test/a_test.exs", :plain, seconds * 1000)
    end

    ranks = Map.new(named, fn {dir, {_seconds, rank}} -> {"#{dir}/test/a_test.exs", rank} end)
    selection = %{tests: Map.keys(ranks), machine_global: MapSet.new(), ranks: ranks, run: nil}
    lanes = Lanes.affected_lanes(Table, root, selection, cap: cap)
    {root, lanes, Map.new(named)}
  end

  defp start_line do
    receive do
      {:mix_shell, :info, ["  " <> line]} ->
        if line =~ "s of wall time on", do: line, else: start_line()

      {:mix_shell, _kind, _line} ->
        start_line()
    after
      0 -> nil
    end
  end

  @tag scenario: "testing/FR-1360/S1"
  test "a far long pole starts before near short items", %{tmp_dir: tmp} do
    assert queue(tmp, [{60, 1}, {90, 2}, {400, :last}], 2) == [{400, :last}, {60, 1}, {90, 2}]
  end

  @tag scenario: "testing/FR-1360/S2"
  test "a rank-0 item still starts first", %{tmp_dir: tmp} do
    assert queue(tmp, [{50, 1}, {400, :last}, {20, 0}], 2) == [{20, 0}, {400, :last}, {50, 1}]
  end

  @tag scenario: "testing/FR-1360/S3"
  test "items under the share keep the rank order", %{tmp_dir: tmp} do
    items = [{150, :last}, {100, 1}] ++ for(n <- 1..9, do: {145 + n, 3})

    assert Enum.sum_by(items, &elem(&1, 0)) == 1_600
    queue = queue(tmp, items, 4)

    assert Enum.find_index(queue, &(&1 == {100, 1})) <
             Enum.find_index(queue, &(&1 == {150, :last}))

    line = start_line()
    assert line =~ "1600 s predicted, about 400 s of wall time on 4 lanes"
    refute line =~ "long poles"
  end

  @tag scenario: "testing/FR-1360/S4"
  test "several long poles go longest first", %{tmp_dir: tmp} do
    items = [{70, 1}, {250, 2}, {380, :last}, {60, 3}, {40, 0}]
    assert Enum.sum_by(items, &elem(&1, 0)) == 800

    assert queue(tmp, items, 2) == [{40, 0}, {380, :last}, {250, 2}, {70, 1}, {60, 3}]
  end

  @tag scenario: "testing/FR-1360/S5"
  test "the setting turns it off and the start line names the poles", %{tmp_dir: tmp} do
    items = [{60, 1}, {90, 2}, {400, :last}]

    assert queue(tmp, items, 2, ", long_pole: 0") == items
    refute start_line() =~ "long poles"

    assert queue(tmp, items, 2) == [{400, :last}, {60, 1}, {90, 2}]
    assert start_line() =~ "long poles: d3 400 s"
  end

  @tag subject: "testing/FR-1360/S5"
  test "the start line names no pole that keeps its place", %{tmp_dir: tmp} do
    assert queue(tmp, [{400, 1}, {390, :last}, {60, 2}], 2) ==
             [{400, 1}, {390, :last}, {60, 2}]

    assert start_line() =~ ~r/on 2 lanes \(given\); long poles: d2 390 s$/
  end

  # A step of `items` in a process of its own, its lanes' slot messages sent to
  # this test; `count` is how many lanes ask, returned as `{pid, take}`.
  defp step(tmp, items, count) do
    me = self()
    bin = Path.join(tmp, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "mix"), "#!/bin/sh\nexit 0\n")
    File.chmod!(Path.join(bin, "mix"), 0o755)
    path = {"PATH", bin <> ":" <> System.get_env("PATH")}

    task =
      Task.async(fn ->
        Gatehouse.Config.put_scoped(:heavy_port, Gatehouse.Ports.heavy_port())
        {root, lanes, _named} = build(tmp, items, 2, "")
        lanes = for {name, dir, args, env} <- lanes, do: {name, dir, args, [path | env]}
        opts = [root: root, table: Table, compile: false, compile_lanes: false]
        Lanes.run(lanes, nil, opts ++ [slots: me, metered: false])
      end)

    takes =
      for _ <- 1..count do
        assert_receive take when elem(take, 0) == :take, 30_000
        {elem(take, 1), take}
      end

    {task, takes}
  end

  # Passes the steps' slot messages on to `pool` until both have ended.
  defp relay(_pool, []), do: :ok

  defp relay(pool, tasks) do
    receive do
      {ref, result} when is_reference(ref) ->
        assert result == :ok
        relay(pool, Enum.reject(tasks, &(&1.ref == ref)))

      {:DOWN, _ref, :process, _pid, :normal} ->
        relay(pool, tasks)

      {:mix_shell, _kind, _line} ->
        relay(pool, tasks)

      message ->
        send(pool, message)
        relay(pool, tasks)
    end
  end

  @tag timeout: 120_000
  @tag scenario: "testing/FR-1360/S6"
  test "two steps on one slot pool start the longer item first", %{tmp_dir: tmp} do
    {short, short_takes} = step(Path.join(tmp, "short"), List.duplicate({60, :last}, 10), 10)
    {long, [{long_pid, _} = long_take]} = step(Path.join(tmp, "long"), [{1_400, :last}], 1)

    # The pool reads its clock before its first message, so every take waits for it.
    {:ok, gate} = Agent.start_link(fn -> :shut end)
    Agent.cast(gate, fn _ -> receive do: (:open -> :open) end)

    clock = fn ->
      Agent.get(gate, & &1, :infinity)
      System.monotonic_time(:millisecond)
    end

    pool = Lanes.slot_pool(units: 2, free: fn -> nil end, clock: clock)
    on_exit(fn -> Process.exit(pool, :kill) end)

    for {_pid, take} <- short_takes ++ [long_take], do: send(pool, take)
    ref = make_ref()
    send(pool, {:status, self(), ref})
    send(gate, :open)

    assert_receive {^ref, %{held: held, waiting: waiting}}, 30_000
    assert long_pid in held
    assert length(held) == 2
    assert waiting == short_takes |> Enum.map(&elem(&1, 0)) |> Enum.reject(&(&1 in held))

    relay(pool, [short, long])
  end
end
