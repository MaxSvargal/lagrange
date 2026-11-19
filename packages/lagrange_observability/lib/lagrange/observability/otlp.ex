defmodule Lagrange.Observability.Otlp do
  @moduledoc """
  Decodes OTLP/HTTP JSON into the platform's records (`observability/FR-023`,
  `FR-015`): a gauge, sum or histogram point is a metric, a log record with
  `lagrange.kind` `state` and a `lagrange.subject` is a state, any other log
  record an event. Attributes outside the allowlist and text bodies are
  dropped and counted.
  """
  @moduledoc tier: :internal

  @dimensions ~w(source repo person account change task lane)
  @allowed MapSet.new(
             ~w(host.name host.arch os.type cpu.logical_number system.filesystem.mountpoint
                system.memory.state process.pid service.instance.id lagrange.kind lagrange.subject) ++
               (@dimensions -- ["source"])
           )
  @standard ~w(system. process. host. db.)

  @type decoded :: %{records: [map()], dropped: non_neg_integer(), unnamed: non_neg_integer()}

  @doc "The dimension names every record carries."
  @spec dimensions() :: [String.t()]
  def dimensions, do: @dimensions

  @doc "The records of an OTLP `kind` (`:metrics` or `:logs`) body, each under `source_id`."
  @spec decode(:metrics | :logs, map(), String.t()) :: decoded()
  def decode(:metrics, body, source_id) do
    for resource <- maps(body["resourceMetrics"]),
        scope <- maps(resource["scopeMetrics"]),
        metric <- maps(scope["metrics"]),
        point <- points(metric),
        reduce: empty() do
      acc -> add(acc, metric_record(metric, point, resource, source_id))
    end
    |> finish()
  end

  def decode(:logs, body, source_id) do
    for resource <- maps(body["resourceLogs"]),
        scope <- maps(resource["scopeLogs"]),
        log <- maps(scope["logRecords"]),
        reduce: empty() do
      acc -> add(acc, log_record(log, resource, source_id))
    end
    |> finish()
  end

  defp empty, do: %{records: [], dropped: 0, unnamed: 0}

  defp add(acc, {record, dropped, unnamed}),
    do: %{
      records: [record | acc.records],
      dropped: acc.dropped + dropped,
      unnamed: acc.unnamed + unnamed
    }

  defp finish(acc), do: %{acc | records: Enum.reverse(acc.records)}

  defp points(metric) do
    Enum.find_value(["gauge", "sum", "histogram"], [], fn type ->
      case metric[type] do
        %{} = data -> Enum.map(maps(data["dataPoints"]), &{type, &1})
        _ -> nil
      end
    end)
  end

  defp metric_record(metric, {type, point}, resource, source_id) do
    {attributes, dropped} = attributes(resource, point)
    name = text(metric["name"])

    record =
      Map.merge(dimensions(attributes, %{}, source_id), %{
        "kind" => "metric",
        "name" => name,
        "unit" => text(metric["unit"]),
        "type" => type,
        "time" => integer(point["timeUnixNano"]),
        "value" => value(type, point),
        "attributes" => attributes
      })
      |> monotonic(type, metric)

    {record, dropped, if(named?(name), do: 0, else: 1)}
  end

  defp monotonic(record, "sum", %{"sum" => %{"isMonotonic" => flag}}) when is_boolean(flag),
    do: Map.put(record, "monotonic", flag)

  defp monotonic(record, _type, _metric), do: record

  defp log_record(log, resource, source_id) do
    {attributes, dropped} = attributes(resource, log)

    {body, body_dropped} =
      case any(log["body"]) do
        %{} = map -> {map, 0}
        nil -> {nil, 0}
        _text -> {nil, 1}
      end

    common = %{"time" => integer(log["timeUnixNano"]), "attributes" => attributes}

    record =
      case {attributes["lagrange.kind"], attributes["lagrange.subject"]} do
        {"state", subject} when is_binary(subject) ->
          Map.merge(common, %{"kind" => "state", "subject" => subject, "value" => body})

        _event ->
          Map.merge(common, %{"kind" => "event", "envelope" => body})
      end

    {Map.merge(dimensions(attributes, body || %{}, source_id), record), dropped + body_dropped, 0}
  end

  defp dimensions(attributes, envelope, source_id) do
    for key <- @dimensions, into: %{} do
      if key == "source",
        do: {key, source_id},
        else: {key, attributes[key] || envelope[key]}
    end
  end

  defp named?(name),
    do: String.starts_with?(name, "lagrange.") or String.starts_with?(name, @standard)

  defp attributes(resource, item) do
    resource_attributes =
      case resource["resource"] do
        %{} = described -> list(described["attributes"])
        _ -> []
      end

    Enum.reduce(resource_attributes ++ list(item["attributes"]), {%{}, 0}, fn
      %{"key" => key} = pair, {kept, dropped} when is_binary(key) ->
        if MapSet.member?(@allowed, key),
          do: {Map.put(kept, key, any(pair["value"])), dropped},
          else: {kept, dropped + 1}

      _malformed, {kept, dropped} ->
        {kept, dropped + 1}
    end)
  end

  defp value("histogram", point),
    do: %{
      "count" => integer(point["count"]),
      "sum" => number(point["sum"]),
      "bounds" => point["explicitBounds"] |> list() |> Enum.map(&number/1),
      "buckets" => Enum.map(list(point["bucketCounts"]), &integer/1)
    }

  defp value(_type, %{"asDouble" => double}) when is_number(double), do: double
  defp value(_type, point), do: integer(point["asInt"])

  defp any(%{"stringValue" => v}), do: v
  defp any(%{"boolValue" => v}), do: v
  defp any(%{"intValue" => v}), do: integer(v)
  defp any(%{"doubleValue" => v}), do: v
  defp any(%{"arrayValue" => %{"values" => values}}), do: Enum.map(list(values), &any/1)

  defp any(%{"kvlistValue" => %{"values" => values}}),
    do:
      for(
        %{"key" => key} = pair when is_binary(key) <- list(values),
        into: %{},
        do: {key, any(pair["value"])}
      )

  defp any(_), do: nil

  defp integer(nil), do: nil
  defp integer(int) when is_integer(int), do: int

  defp integer(text) when is_binary(text) do
    case Integer.parse(text) do
      {int, ""} -> int
      _ -> nil
    end
  end

  defp integer(number) when is_float(number), do: trunc(number)
  defp integer(_malformed), do: nil

  defp number(number) when is_number(number), do: number
  defp number(_malformed), do: nil

  defp text(text) when is_binary(text), do: text
  defp text(_malformed), do: ""

  defp maps(items), do: items |> list() |> Enum.filter(&is_map/1)

  defp list(items) when is_list(items), do: items
  defp list(_), do: []
end
