defmodule Lagrange.Observability.Agent.Summary do
  @moduledoc """
  Folds a gate run's green `gate_step` rows into one `gate_steps` row
  (`observability/FR-027`). A run is the rows sharing `repo`, `source` and
  `at`, as one `Gatehouse.Catches.record/4` call writes them. Failed,
  warned, skipped and other steps, a green step a `step_flake` row of the
  run names, and every other kind pass through as they are.
  """
  @moduledoc tier: :internal

  alias Lagrange.Observability.Events

  @green ~w(ok cached unaffected)
  @run_kinds ~w(gate_step step_flake gate_run)
  @hold_seconds 60
  @summed ~w(wait_s queued_ms cpu_s)

  @typedoc "A decoded row and the byte position just past its line."
  @type line :: {map(), non_neg_integer()}

  @doc """
  The rows of `lines` to send now, green steps folded per run, and the byte
  position the next read starts from. A run with green steps, no `gate_run`
  yet and an `at` younger than 60 s at `now` is held, and so is every line
  from its first: the next read sees it whole.
  """
  @spec live([line()], DateTime.t()) :: {[map()], non_neg_integer() | nil}
  def live(lines, now) do
    open =
      lines
      |> Enum.map(&elem(&1, 0))
      |> Enum.group_by(&key/1)
      |> Enum.filter(fn {key, rows} -> key != nil and open?(rows, now) end)
      |> MapSet.new(&elem(&1, 0))

    take(lines, open, false)
  end

  @doc """
  The rows of a chunk of `lines` cut at a row count, green steps folded per
  run; the run the cut splits, named by `held`, is left for the next chunk
  unless it is all the chunk holds.
  """
  @spec chunk([line()], MapSet.t()) :: {[map()], non_neg_integer() | nil}
  def chunk(lines, held), do: take(lines, held, true)

  @doc "The run key of `row`: `{repo, source, at}` for a gate run's rows, else `nil`."
  @spec key(map()) :: {term(), term(), String.t()} | nil
  def key(%{"kind" => kind, "at" => at} = row) when kind in @run_kinds and is_binary(at),
    do: {row["repo"], row["source"], at}

  def key(_row), do: nil

  defp open?(rows, now) do
    green? = Enum.any?(rows, &green?/1)
    ran? = Enum.any?(rows, &(&1["kind"] == "gate_run"))
    green? and not ran? and young?(hd(rows)["at"], now)
  end

  defp young?(at, now) do
    case DateTime.from_iso8601(at) do
      {:ok, at, _} -> DateTime.diff(now, at) < @hold_seconds
      _ -> false
    end
  end

  defp take(lines, held, progress?) do
    indexed = Enum.with_index(lines)
    cut = cut(indexed, held, length(lines))
    cut = if progress? and cut == 0, do: length(lines), else: cut
    {taken, _rest} = Enum.split(lines, cut)

    position = if taken == [], do: nil, else: taken |> List.last() |> elem(1)
    {fold(Enum.map(taken, &elem(&1, 0))), position}
  end

  defp cut(indexed, held, count) do
    first =
      Enum.find_value(indexed, count, fn {{row, _}, index} ->
        if MapSet.member?(held, key(row)), do: index
      end)

    split =
      indexed
      |> Enum.group_by(fn {{row, _}, _} -> key(row) end, &elem(&1, 1))
      |> Enum.find_value(fn {key, indexes} ->
        min = Enum.min(indexes)
        if key != nil and min < first and Enum.max(indexes) >= first, do: min
      end)

    if split, do: cut(indexed, MapSet.put(held, key_at(indexed, split)), count), else: first
  end

  defp key_at(indexed, index), do: indexed |> Enum.at(index) |> elem(0) |> elem(0) |> key()

  @doc "`rows` with each run's green steps folded into one `gate_steps` row, at the first one's place."
  @spec fold([map()]) :: [map()]
  def fold(rows) do
    groups = rows |> Enum.filter(&key/1) |> Enum.group_by(&key/1)

    folded =
      for {key, members} <- groups, into: %{} do
        flaky = for %{"kind" => "step_flake", "data" => %{"step" => step}} <- members, do: step
        green = Enum.filter(members, &(green?(&1) and &1["data"]["step"] not in flaky))
        {key, green}
      end

    {out, _done} =
      Enum.flat_map_reduce(rows, MapSet.new(), fn row, done ->
        green = Map.get(folded, key(row), [])

        cond do
          green == [] or row not in green -> {[row], done}
          MapSet.member?(done, key(row)) -> {[], done}
          true -> {[summary(green)], MapSet.put(done, key(row))}
        end
      end)

    out
  end

  defp green?(%{"kind" => "gate_step", "data" => %{"status" => status}}), do: status in @green
  defp green?(_row), do: false

  @doc "The `gate_steps` row of a run's green `rows`; its id is derived from theirs."
  @spec summary([map()]) :: map()
  def summary([first | _] = rows) do
    ids = rows |> Enum.map(&Events.event_id/1) |> Enum.sort() |> Enum.join("\n")
    id = :crypto.hash(:sha256, ids) |> binary_part(0, 16) |> Base.encode16(case: :lower)

    entries =
      rows
      |> Enum.group_by(&{&1["data"]["step"], &1["data"]["status"]}, & &1["data"])
      |> Enum.map(fn {{step, status}, data} -> entry(step, status, data) end)
      |> Enum.sort_by(&{&1["step"], &1["status"]})

    first
    |> Map.drop(["id", "kind", "data"])
    |> Map.merge(%{
      "id" => id,
      "kind" => "gate_steps",
      "data" =>
        first["data"]
        |> Map.take(["gate", "tree"])
        |> Map.put("steps", entries)
    })
  end

  defp entry(step, status, data) do
    base = %{
      "step" => step,
      "status" => status,
      "count" => length(data),
      "seconds" =>
        data |> Enum.map(&number(&1["seconds"])) |> Enum.reject(&is_nil/1) |> Enum.sum()
    }

    base =
      Enum.reduce(@summed, base, fn field, acc ->
        case data |> Enum.map(&number(&1[field])) |> Enum.reject(&is_nil/1) do
          [] -> acc
          values -> Map.put(acc, field, Enum.sum(values))
        end
      end)

    case data |> Enum.map(&number(&1["peak_mb"])) |> Enum.reject(&is_nil/1) do
      [] -> base
      values -> Map.put(base, "peak_mb", Enum.max(values))
    end
  end

  defp number(value) when is_number(value), do: value
  defp number(_value), do: nil
end
