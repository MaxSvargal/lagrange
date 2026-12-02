defmodule Lagrange.Observability.Test.Otlp do
  @moduledoc "OTLP/HTTP JSON fixtures and a post through the ingest plug."

  import Plug.Test
  import Plug.Conn

  @doc "A metrics body: `metrics` are `{name, unit, value, attributes}`."
  def metrics(metrics, resource \\ %{"host.name" => "fixture"}) do
    %{
      "resourceMetrics" => [
        %{
          "resource" => %{"attributes" => attributes(resource)},
          "scopeMetrics" => [
            %{
              "metrics" =>
                for {name, unit, value, attrs} <- metrics do
                  %{
                    "name" => name,
                    "unit" => unit,
                    "gauge" => %{
                      "dataPoints" => [
                        %{
                          "timeUnixNano" => "1763550000000000000",
                          "asDouble" => value,
                          "attributes" => attributes(attrs)
                        }
                      ]
                    }
                  }
                end
            }
          ]
        }
      ]
    }
  end

  defp base do
    case :persistent_term.get({__MODULE__, :base}, nil) do
      nil ->
        base = System.system_time(:microsecond)
        :persistent_term.put({__MODULE__, :base}, base)
        base

      base ->
        base
    end
  end

  @doc "OTLP attributes from a map of strings and integers."
  def attributes(map) do
    for {key, value} <- map do
      %{"key" => key, "value" => any(value)}
    end
  end

  @doc "An OTLP AnyValue."
  def any(value) when is_binary(value), do: %{"stringValue" => value}
  def any(value) when is_integer(value), do: %{"intValue" => Integer.to_string(value)}
  def any(value) when is_float(value), do: %{"doubleValue" => value}
  def any(value) when is_boolean(value), do: %{"boolValue" => value}
  def any(nil), do: %{}

  def any(value) when is_map(value),
    do: %{"kvlistValue" => %{"values" => attributes(value)}}

  def any(value) when is_list(value),
    do: %{"arrayValue" => %{"values" => Enum.map(value, &any/1)}}

  @doc """
  Posts `body` to the ingest at `path` with `token` and `seq`; returns the conn.
  A `seq` below 2^32 counts microseconds from the run's start, so it reads as
  a batch created now, as an agent's sequence does.
  """
  def post(path, token, body, seq \\ nil, method \\ :post) do
    seq = if is_integer(seq) and seq < 4_294_967_296, do: base() + seq, else: seq

    method
    |> conn(path, if(is_binary(body), do: body, else: JSON.encode!(body)))
    |> put_req_header("content-type", "application/json")
    |> then(&if token, do: put_req_header(&1, "authorization", "Bearer " <> token), else: &1)
    |> then(&if seq, do: put_req_header(&1, "x-lagrange-sequence", to_string(seq)), else: &1)
    |> Lagrange.Observability.Ingest.call([])
  end

  @doc "A logs body: one log record per envelope map, the envelope as its body."
  def logs(envelopes) do
    records = for envelope <- envelopes, do: %{"body" => any(envelope)}
    %{"resourceLogs" => [%{"scopeLogs" => [%{"logRecords" => records}]}]}
  end
end
