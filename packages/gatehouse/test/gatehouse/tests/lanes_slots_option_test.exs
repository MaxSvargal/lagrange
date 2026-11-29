defmodule Gatehouse.Tests.LanesSlotsOptionTest do
  @moduledoc """
  `Lanes.run/3` given `slots:` takes its lanes' slots from that pool and
  never from the node's registered one, so a test can run the lane runner
  beside its neighbours (`testing/FR-1333`, design D7).
  """
  use ExUnit.Case, async: true
  # protects: a lane run given its own slot pool takes no slot from a neighbour's pool

  alias Gatehouse.Tests.Lanes

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  # Pinned wide, so a pool built from the table would hold every lane at once.
  defmodule Table do
    def base_lanes, do: []
    def split(_name), do: :partitioned
    def at_once, do: 8
    def cases, do: 1
  end

  # A `mix` that records its lane's start and end in milliseconds.
  @stub """
  #!/bin/sh
  now() { perl -MTime::HiRes=time -e 'printf "%d", time*1000'; }
  start=$(now)
  sleep 0.4
  echo "$LANE $start $(now)" >> "$RECORD"
  echo "1 test, 0 failures"
  """

  # The checkout is `proj` under the tmp dir; the stub and its record stay beside it.
  setup %{tmp_dir: tmp} do
    root = Path.join(tmp, "proj")
    bin = Path.join(tmp, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "mix"), @stub)
    File.chmod!(Path.join(bin, "mix"), 0o755)
    for name <- ~w(a b c), do: File.mkdir_p!(Path.join(root, name))
    {_, 0} = System.cmd("git", ["init", "-b", "main", "-q"], cd: root)
    %{root: root, bin: bin, record: Path.join(tmp, "record")}
  end

  defp lanes(%{bin: bin, record: record}) do
    for name <- ~w(a b c) do
      {name, name, [],
       [{"PATH", bin <> ":" <> System.get_env("PATH")}, {"RECORD", record}, {"LANE", name}]}
    end
  end

  defp spans(record) do
    record
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.map(fn line ->
      [lane, from, to] = String.split(line)
      {lane, String.to_integer(from), String.to_integer(to)}
    end)
  end

  @tag subject: "Gatehouse.Tests.Lanes.run/3"
  test "lanes given a one-slot pool run one at a time", %{root: root, record: record} = context do
    pool = Lanes.slot_pool(units: 1, free: fn -> nil end)
    on_exit(fn -> Process.exit(pool, :kill) end)

    Lanes.run(lanes(context), nil,
      root: root,
      table: Table,
      compile: false,
      compile_lanes: false,
      metered: false,
      slots: pool
    )

    spans = spans(record) |> Enum.sort_by(&elem(&1, 1))
    assert Enum.map(spans, &elem(&1, 0)) |> Enum.sort() == ~w(a b c)

    for [{_, _, ended}, {_, started, _}] <- Enum.chunk_every(spans, 2, 1, :discard),
        do: assert(started >= ended)
  end

  @tag subject: "Gatehouse.Tests.Lanes.run/3"
  test "no lane starts while its own pool is held, and all run once it is freed",
       %{root: root, record: record} = context do
    pool = Lanes.slot_pool(units: 1, free: fn -> nil end)
    holder = spawn(fn -> receive do: (:never -> :ok) end)
    send(pool, {:take, holder, 1})

    on_exit(fn ->
      Process.exit(holder, :kill)
      Process.exit(pool, :kill)
    end)

    run =
      Task.async(fn ->
        Lanes.run(lanes(context), nil,
          root: root,
          table: Table,
          compile: false,
          compile_lanes: false,
          metered: false,
          slots: pool
        )
      end)

    assert Task.yield(run, 1_500) == nil
    refute File.exists?(record)

    send(pool, {:give, holder})
    Task.await(run, 30_000)
    assert spans(record) |> Enum.map(&elem(&1, 0)) |> Enum.sort() == ~w(a b c)
  end

  @tag subject: "Gatehouse.Tests.Lanes.with_slot/5"
  test "a slot taken from a full pool of its own waits, though the node has slots",
       %{root: root} do
    pool = Lanes.slot_pool(units: 1, free: fn -> nil end)
    holder = spawn(fn -> receive do: (:never -> :ok) end)
    send(pool, {:take, holder, 1})

    on_exit(fn ->
      Process.exit(holder, :kill)
      Process.exit(pool, :kill)
    end)

    assert_raise Mix.Error, "waited 0 s for a lane slot", fn ->
      Lanes.with_slot(Table, fn -> File.write!(Path.join(root, "ran"), "") end, "lane", 300, pool)
    end

    refute File.exists?(Path.join(root, "ran"))
  end
end
