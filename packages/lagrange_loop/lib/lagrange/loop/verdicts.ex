defmodule Lagrange.Loop.Verdicts do
  @moduledoc """
  The host's verdict stream as the reactor reads and writes it
  (`deployment/FR-359`): one JSON row per line, written by the loop host's
  `lagrange-verdict` and appended to here by the reactor. A row has `row`
  (`started`, `verdict`, `classified`), an `id` unique to it, the `run`
  (`GATE:SHA:RUN`) it belongs to and the run's fields. A second row with
  an id already read is dropped, as `lagrange-verdicts` drops it.
  """
  @moduledoc tier: :internal

  @default "/var/lib/lagrange/verdicts/stream.jsonl"

  @doc "The stream path: `LAGRANGE_VERDICTS`, else the host's default."
  @spec path() :: Path.t()
  def path, do: Lagrange.Env.get("LAGRANGE_VERDICTS") || @default

  @doc "The rows of the stream at `path`, oldest first, each id once; a line that does not parse is skipped."
  @spec read(Path.t()) :: [map()]
  def read(path) do
    case File.read(path) do
      {:ok, text} -> parse(text)
      {:error, _} -> []
    end
  end

  @doc """
  The finished rows of `gates` in the stream at `path`, oldest first; no line of
  another gate is decoded (`coding-loop/FR-12412`).
  """
  @spec of_gates(Path.t(), [String.t()]) :: {:ok, [map()]} | {:error, File.posix()}
  def of_gates(path, gates) do
    marks = for gate <- gates, do: ~s("gate":"#{gate}")

    with {:ok, text} <- File.read(path) do
      {:ok,
       text
       |> String.split("\n")
       |> Enum.filter(&String.contains?(&1, marks))
       |> Enum.join("\n")
       |> parse()
       |> finished()}
    end
  end

  @doc "The rows of the stream text `text`, as `read/1` returns them."
  @spec parse(String.t()) :: [map()]
  def parse(text) do
    text
    |> String.split("\n", trim: true)
    |> Enum.flat_map(fn line ->
      case JSON.decode(line) do
        {:ok, %{"id" => id} = row} when is_binary(id) -> [row]
        _ -> []
      end
    end)
    |> Enum.uniq_by(& &1["id"])
  end

  @doc """
  Appends `row` to the stream at `path` as one line in one write, unless a
  row with its id is there. Rows of 4 KiB and more are refused.
  """
  @spec append(Path.t(), map()) :: :ok | {:error, term()}
  def append(path, %{"id" => id} = row) do
    line = JSON.encode!(row) <> "\n"

    cond do
      byte_size(line) >= 4096 -> {:error, :too_long}
      Enum.any?(read(path), &(&1["id"] == id)) -> :ok
      true -> write(path, line)
    end
  end

  defp write(path, line) do
    File.mkdir_p!(Path.dirname(path))
    File.write(path, line, [:append])
  end

  @doc """
  Whether `row` is a pass: its status is the host stream's `green` or the
  checkout store's `ok` (`coding-loop/FR-602`).
  """
  @spec passed?(map()) :: boolean()
  def passed?(row), do: row["status"] in ["green", "ok"]

  @doc "The verdict rows (finished runs) of `rows`."
  @spec finished([map()]) :: [map()]
  def finished(rows), do: Enum.filter(rows, &(&1["row"] == "verdict"))

  @doc """
  The newest finished row of `commit` and `gate` in `rows` by end time, or
  `nil`: the commit's verdict for that gate.
  """
  @spec latest([map()], String.t(), String.t()) :: map() | nil
  def latest(rows, commit, gate) do
    rows
    |> finished()
    |> Enum.filter(&(&1["commit"] == commit and &1["gate"] == gate))
    |> Enum.max_by(&{&1["ended_at"] || "", index(rows, &1)}, fn -> nil end)
  end

  defp index(rows, row), do: Enum.find_index(rows, &(&1 == row))
end
