defmodule Gatehouse.Seat.Peak do
  @moduledoc """
  The peak resident memory of a seat holder's process tree (`gates/FR-056`):
  the holder's process and every process it started, summed from `ps` every
  2 s while it holds its share. A run that ends with exit 0 or 1 appends one
  row (gate, run, wall seconds, peak bytes) to `gate-peaks`, which keeps the
  last 50 rows of each gate.
  """

  @sample_ms 2_000
  @kept 50
  @stop_ms 5_000

  @type t :: %{gate: String.t(), run: String.t(), sampler: pid(), started: integer()}

  @doc "The ledger file."
  @spec path(keyword()) :: Path.t()
  def path(opts \\ []), do: Path.join(Gatehouse.Seat.base(opts), "gate-peaks")

  @doc "Starts sampling the tree of this OS process for run `run` of `gate`."
  @spec start(String.t(), String.t()) :: t()
  def start(gate, run) do
    root = System.pid()

    %{
      gate: gate,
      run: run,
      sampler: spawn(fn -> sample(root, 0) end),
      started: System.monotonic_time(:millisecond)
    }
  end

  @doc "Stops sampling; a run ending with `status` 0 or 1 appends its row."
  @spec stop(t(), non_neg_integer(), keyword()) :: :ok
  def stop(%{sampler: sampler} = run, status, opts \\ []) do
    ref = make_ref()
    send(sampler, {:stop, self(), ref})

    receive do
      {^ref, peak} when status in [0, 1] and peak > 0 -> append(row(run, peak), opts)
      {^ref, _peak} -> :ok
    after
      @stop_ms ->
        Process.exit(sampler, :kill)
        :ok
    end
  end

  @doc "The ledger's rows, oldest first."
  @spec rows(keyword()) :: [map()]
  def rows(opts \\ []) do
    with {:ok, text} <- File.read(path(opts)) do
      for line <- String.split(text, "\n", trim: true), {:ok, row} <- [JSON.decode(line)], do: row
    else
      _ -> []
    end
  end

  defp sample(root, peak) do
    peak = max(peak, tree_bytes(root))

    receive do
      {:stop, from, ref} -> send(from, {ref, peak})
    after
      @sample_ms -> sample(root, peak)
    end
  end

  defp tree_bytes(root) do
    case System.cmd("ps", ["-A", "-o", "pid=,ppid=,rss="]) do
      {out, 0} -> out |> processes() |> tree_kib(root) |> Kernel.*(1024)
      _ -> 0
    end
  rescue
    _ -> 0
  end

  defp processes(ps) do
    for line <- String.split(ps, "\n", trim: true),
        [pid, ppid, rss] <- [String.split(line)],
        {kib, ""} <- [Integer.parse(rss)],
        do: {pid, ppid, kib}
  end

  defp tree_kib(processes, root) do
    children = Enum.group_by(processes, &elem(&1, 1))
    kib = Map.new(processes, fn {pid, _ppid, kib} -> {pid, kib} end)
    root |> tree(children) |> Enum.map(&Map.get(kib, &1, 0)) |> Enum.sum()
  end

  defp tree(pid, children),
    do: [pid | Enum.flat_map(Map.get(children, pid, []), &tree(elem(&1, 0), children))]

  defp row(run, peak) do
    %{
      gate: run.gate,
      run: run.run,
      wall_s: round((System.monotonic_time(:millisecond) - run.started) / 1000),
      peak: peak,
      pid: System.pid(),
      at: DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()
    }
  end

  # The whole file is rewritten through a rename, so a reader never meets half a row.
  defp append(row, opts) do
    path = path(opts)
    temporary = "#{path}.#{System.pid()}"
    rows = keep(rows(opts) ++ [row |> JSON.encode!() |> JSON.decode!()])

    with :ok <- File.mkdir_p(Path.dirname(path)),
         :ok <- File.write(temporary, Enum.map_join(rows, &(JSON.encode!(&1) <> "\n"))),
         :ok <- File.rename(temporary, path) do
      :ok
    else
      _ -> :ok
    end
  end

  defp keep(rows) do
    counts = Enum.frequencies_by(rows, & &1["gate"])

    {kept, _left} =
      Enum.flat_map_reduce(rows, counts, fn row, left ->
        count = left[row["gate"]]
        {if(count <= @kept, do: [row], else: []), Map.put(left, row["gate"], count - 1)}
      end)

    kept
  end
end
