defmodule Gatehouse.Events.Import do
  @moduledoc """
  The one-time import of the catch ledger, the friction ledger and the
  verdict record into the event file (`verification/FR-1129`). Each row
  becomes an event marked `imported`, with the time, sha and branch the row
  holds, actor `unknown` and null for the rest; message, fix and finding
  text is dropped, a finding kept as its signature. A ledger row that a gate
  also wrote as a live `gate_step` is skipped. An event's id is a hash
  of its source, its row and the row's occurrence among equal rows, so a
  second run, or a run after the source was compacted, adds only new rows.
  """

  alias Gatehouse.Events

  @doc false
  @spec run(Path.t(), keyword()) :: {:ok, non_neg_integer()} | {:error, String.t()}
  def run(root, opts \\ []) do
    case Events.path(root) do
      nil ->
        {:error, "events not imported: #{root} is not in git"}

      path ->
        Events.locked(path, fn -> import(root, path, opts) end)
    end
  end

  defp import(root, path, opts) do
    shared = Path.dirname(path)
    present = Events.decode(root)
    known = MapSet.new(present, & &1["id"])

    live =
      MapSet.new(
        for(%{"kind" => "gate_step"} = event <- present, !event["imported"], do: live_key(event))
      )

    base = base(root, opts)

    events =
      Enum.flat_map(
        [
          {"ledger.tsv", &catch_row/1},
          {"friction.tsv", &friction_row/1},
          {"verdicts.jsonl", &verdict_row/1}
        ],
        fn {file, convert} -> rows(Path.join(shared, file), file, convert, base) end
      )

    fresh =
      Enum.reject(
        events,
        &(MapSet.member?(known, &1["id"]) or
            (&1["source"] == "ledger" and MapSet.member?(live, live_key(&1))))
      )

    File.write!(path, Enum.map(fresh, &Events.line/1), [:append])
    {:ok, length(fresh)}
  end

  # A gate with events writes each step to the ledger and as a live event; the
  # ledger row is the same step at the same minute and commit.
  defp live_key(%{"at" => at, "sha" => sha, "data" => data}),
    do: {String.slice(at, 0, 16), data["gate"], data["step"], String.slice(sha || "", 0, 7)}

  defp base(root, opts) do
    test? = Keyword.get_lazy(opts, :test, &Events.test_run?/0)

    %{
      "v" => 1,
      "repo" => Events.context(root, %{})["repo"],
      "actor" => "unknown",
      "ctx" => "imported",
      "imported" => true
    }
    |> then(&if test?, do: Map.put(&1, "test", true), else: &1)
  end

  defp rows(path, file, convert, base) do
    case File.read(path) do
      {:ok, text} ->
        {events, _seen} =
          text
          |> String.split("\n", trim: true)
          |> Enum.flat_map_reduce(%{}, fn line, seen ->
            n = Map.get(seen, line, 0)

            events =
              case convert.(line) do
                %{} = fields ->
                  event = Map.merge(base, fields)
                  [Map.put(event, "id", Events.id({file, line, n}))]

                nil ->
                  []
              end

            {events, Map.put(seen, line, n + 1)}
          end)

        events

      {:error, _} ->
        []
    end
  end

  defp catch_row(line) do
    case String.split(line, "\t") do
      [at, gate, step, status, seconds, sha | detail] ->
        data = %{
          "gate" => Events.key(gate),
          "step" => Events.key(step),
          "status" => Events.key(status),
          "seconds" => number(seconds)
        }

        data =
          case detail do
            [message | _] when message != "" ->
              Map.put(data, "signature", Events.signature(message))

            _ ->
              data
          end

        event(at, "gate_step", "ledger", nil, sha, data)

      _ ->
        nil
    end
  end

  defp friction_row(line) do
    case String.split(line, "\t") do
      [at, source, key, branch, head | _fix] ->
        event(at, "refusal", "friction", branch, head, %{
          "source" => Events.key(source),
          "key" => Events.key(key)
        })

      _ ->
        nil
    end
  end

  defp verdict_row(line) do
    case JSON.decode(line) do
      {:ok, %{"at" => at} = verdict} ->
        failed =
          for %{"step" => step} = failure <- List.wrap(verdict["failed"]),
              do: %{
                "step" => Events.key(step),
                "signature" => Events.signature(failure["finding"] || "")
              }

        event(at, "verdict", "verdicts", nil, verdict["commit"], %{
          "gate" => Events.key(verdict["gate"] || ""),
          "status" => Events.key(verdict["status"] || ""),
          "failed" => failed
        })

      _ ->
        nil
    end
  end

  defp event(at, kind, source, lane, sha, data) do
    case DateTime.from_iso8601(at) do
      {:ok, _, _} ->
        %{
          "at" => at,
          "kind" => kind,
          "source" => source,
          "lane" => present(lane),
          "change" => nil,
          "task" => nil,
          "model" => nil,
          "effort" => nil,
          "sha" => present(sha),
          "data" => data
        }

      _ ->
        nil
    end
  end

  defp number(text) do
    case Float.parse(text) do
      {value, _} -> value
      :error -> nil
    end
  end

  defp present(""), do: nil
  defp present(value), do: value
end
