defmodule Gatehouse.Events.Compact do
  @moduledoc """
  The retention of the event file (`verification/FR-1128`): events older
  than the retention fold into one `aggregate` row per ISO week and (repo,
  lane, change, kind, actor, model), holding the count, the sum of each
  numeric field and the count of each key value. Test and excluded events
  past the retention are dropped; aggregate and exclusion rows are kept,
  and an aggregate of the same week and key is merged, so a second run
  changes nothing.
  """

  alias Gatehouse.Events

  @retain_days 180
  @group ~w(repo lane change actor model)

  @doc false
  @spec run(Path.t(), keyword()) :: :ok | {:error, String.t()}
  def run(root, opts) do
    case Events.path(root) do
      nil -> {:error, "events not compacted: #{root} is not in git"}
      path -> Events.locked(path, fn -> compact(path, cutoff(root, opts)) end)
    end
  end

  defp cutoff(root, opts) do
    days =
      Keyword.get_lazy(opts, :retain_days, fn ->
        Keyword.get(Gatehouse.Config.section(:events, root), :retain_days, @retain_days)
      end)

    opts |> Keyword.get_lazy(:now, &DateTime.utc_now/0) |> DateTime.add(-days, :day)
  end

  defp compact(path, cutoff) do
    case File.read(path) do
      {:ok, text} ->
        rows = for line <- String.split(text, "\n", trim: true), do: {line, decode(line)}
        events = for {_line, %{} = event} <- rows, do: event
        excluded = Events.excluded(events)
        old? = &old?(&1, cutoff)

        if Enum.any?(events, old?),
          do: rewrite(path, text, rows, old?, excluded),
          else: :ok

      {:error, :enoent} ->
        :ok

      {:error, reason} ->
        {:error, "events not compacted: #{path}: #{:file.format_error(reason)}"}
    end
  end

  defp rewrite(path, text, rows, old?, excluded) do
    folded =
      for {_line, %{} = event} <- rows,
          old?.(event),
          event["test"] != true,
          not MapSet.member?(excluded, event["id"]),
          reduce: %{} do
        acc -> Map.update(acc, group(event), fold(nil, event), &fold(&1, event))
      end

    {kept, folded} =
      Enum.flat_map_reduce(rows, folded, fn
        {line, %{"kind" => "aggregate"} = row}, acc ->
          key = {row["data"]["week"], row["data"]["kind"], Map.take(row, @group)}

          case Map.pop(acc, key) do
            {nil, acc} -> {[line], acc}
            {more, acc} -> {[Events.line(merge(row, more))], acc}
          end

        {line, event}, acc ->
          if is_map(event) and old?.(event),
            do: {[], acc},
            else: {[String.trim_trailing(line, "\n") <> "\n"], acc}
      end)

    added = for {key, totals} <- Enum.sort(folded), do: Events.line(aggregate(key, totals))
    body = IO.iodata_to_binary(added ++ kept)
    temporary = "#{path}.#{System.unique_integer([:positive])}"
    File.write!(temporary, body)

    {:ok, now} = File.read(path)
    tail = binary_part(now, byte_size(text), byte_size(now) - byte_size(text))
    if tail != "", do: File.write!(temporary, tail, [:append])
    File.rename!(temporary, path)
  end

  defp old?(%{"kind" => kind, "at" => at}, cutoff) when kind not in ["aggregate", "exclude"] do
    case DateTime.from_iso8601(at) do
      {:ok, at, _} -> DateTime.compare(at, cutoff) == :lt
      _ -> false
    end
  end

  defp old?(_event, _cutoff), do: false

  defp group(event) do
    {:ok, at, _} = DateTime.from_iso8601(event["at"])
    {year, week} = :calendar.iso_week_number(Date.to_erl(DateTime.to_date(at)))
    label = "#{year}-W#{String.pad_leading(Integer.to_string(week), 2, "0")}"
    {label, event["kind"], Map.take(event, @group)}
  end

  defp fold(nil, event), do: fold(%{"count" => 0, "sums" => %{}, "values" => %{}}, event)

  defp fold(totals, %{"data" => data}) when is_map(data) do
    Enum.reduce(data, %{totals | "count" => totals["count"] + 1}, fn
      {key, value}, acc when is_number(value) ->
        update_in(acc, ["sums", key], &((&1 || 0) + value))

      {key, true}, acc ->
        update_in(acc, ["sums", key], &((&1 || 0) + 1))

      {key, value}, acc when is_binary(value) ->
        values = Map.get(acc["values"], key, %{})
        put_in(acc, ["values", key], Map.update(values, value, 1, &(&1 + 1)))

      _other, acc ->
        acc
    end)
  end

  defp fold(totals, _event), do: %{totals | "count" => totals["count"] + 1}

  defp merge(row, more) do
    data = row["data"]

    totals = %{
      "count" => data["count"] + more["count"],
      "sums" => Map.merge(data["sums"], more["sums"], fn _k, a, b -> a + b end),
      "values" =>
        Map.merge(data["values"], more["values"], fn _k, a, b ->
          Map.merge(a, b, fn _v, x, y -> x + y end)
        end)
    }

    put_in(row, ["data"], Map.merge(data, totals))
  end

  defp aggregate({week, kind, context}, totals) do
    start = week_start(week)

    row =
      Map.merge(
        %{"v" => 1, "at" => start, "kind" => "aggregate", "source" => "compact"},
        context
      )
      |> Map.put("data", Map.merge(%{"kind" => kind, "week" => week}, totals))

    Map.put(row, "id", Events.id({week, kind, context}))
  end

  defp week_start(label) do
    [year, week] = String.split(label, "-W")
    {year, week} = {String.to_integer(year), String.to_integer(week)}
    jan4 = Date.new!(year, 1, 4)
    monday = jan4 |> Date.beginning_of_week() |> Date.add((week - 1) * 7)
    DateTime.to_iso8601(DateTime.new!(monday, ~T[00:00:00], "Etc/UTC"))
  end

  defp decode(line) do
    case JSON.decode(line) do
      {:ok, %{} = event} -> event
      _ -> nil
    end
  end
end
