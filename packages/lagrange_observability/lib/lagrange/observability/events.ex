defmodule Lagrange.Observability.Events do
  @moduledoc """
  Writes a batch's event records as event rows (`observability/FR-025`):
  once per source and event id, the envelope `id` or a digest of the
  envelope; an event past the retention is dropped; an unreadable `at`
  takes the batch's time and is marked estimated.
  """
  @moduledoc tier: :internal

  alias Lagrange.Observability.Config

  @dimensions ~w(repo change task lane account)

  @doc """
  Inserts the event records of `records` for `source_id` from the batch of
  `seq`; answers the rows written and the rows already held.
  """
  @spec put(String.t(), integer(), [map()], DateTime.t()) ::
          %{events: non_neg_integer(), duplicate_events: non_neg_integer()}
  def put(source_id, seq, records, now \\ DateTime.utc_now()) do
    cutoff = DateTime.add(now, -Config.event_retention_days(), :day)

    rows =
      records
      |> Enum.flat_map(&row(&1, seq))
      |> Enum.filter(&(DateTime.compare(&1.at, cutoff) != :lt))
      |> Enum.uniq_by(& &1.event_id)

    insert(source_id, seq, rows)
  end

  @doc "The event id of `envelope`: its `id`, else 32 hex digits of SHA-256 over its canonical JSON."
  @spec event_id(map()) :: String.t()
  def event_id(%{"id" => id}) when is_binary(id) and id != "", do: id

  def event_id(envelope),
    do:
      :crypto.hash(:sha256, canonical(envelope))
      |> binary_part(0, 16)
      |> Base.encode16(case: :lower)

  @doc "JSON with every object's keys sorted, so equal maps encode equal."
  @spec canonical(term()) :: iodata()
  def canonical(%{} = map) do
    pairs =
      map
      |> Enum.map(fn {key, value} -> {to_string(key), value} end)
      |> Enum.sort()
      |> Enum.map(fn {key, value} -> [JSON.encode!(key), ?:, canonical(value)] end)

    [?{, Enum.intersperse(pairs, ?,), ?}]
  end

  def canonical(list) when is_list(list),
    do: [?[, Enum.intersperse(Enum.map(list, &canonical/1), ?,), ?]]

  def canonical(value), do: JSON.encode!(value)

  defp row(%{"kind" => "event"} = record, seq) do
    envelope = if is_map(record["envelope"]), do: record["envelope"], else: %{}
    {at, estimated} = at(envelope["at"], seq)

    [
      Map.merge(
        %{
          event_id: event_id(envelope),
          kind: text(envelope["kind"]) || "unknown",
          at: at,
          estimated: estimated,
          data: if(is_map(envelope["data"]), do: envelope["data"], else: %{}),
          envelope: Map.delete(envelope, "data")
        },
        Map.new(@dimensions, &{String.to_atom(&1), text(record[&1]) || text(envelope[&1])})
      )
    ]
  end

  defp row(_record, _seq), do: []

  defp at(text, seq) when is_binary(text) do
    case DateTime.from_iso8601(text) do
      {:ok, at, _offset} -> {at, false}
      _error -> {batch_time(seq), true}
    end
  end

  defp at(_text, seq), do: {batch_time(seq), true}

  defp batch_time(seq), do: DateTime.from_unix!(seq, :microsecond)

  defp text(value) when is_binary(value) and value != "", do: value
  defp text(_value), do: nil

  defp insert(_source_id, _seq, []), do: %{events: 0, duplicate_events: 0}

  defp insert(source_id, seq, rows) do
    column = fn key -> Enum.map(rows, &Map.fetch!(&1, key)) end

    %{num_rows: written} =
      Lagrange.Resource.repo().query!(
        """
        INSERT INTO observability_events
          (source_id, seq, event_id, kind, at, estimated, repo, change, task, lane, account, data,
           envelope)
        SELECT $1, $2, * FROM unnest($3::text[], $4::text[], $5::timestamp[], $6::boolean[],
          $7::text[], $8::text[], $9::text[], $10::text[], $11::text[], $12::jsonb[], $13::jsonb[])
        ON CONFLICT (source_id, event_id) DO NOTHING
        """,
        [
          Ecto.UUID.dump!(source_id),
          seq,
          column.(:event_id),
          column.(:kind),
          Enum.map(rows, &DateTime.to_naive(&1.at)),
          column.(:estimated),
          column.(:repo),
          column.(:change),
          column.(:task),
          column.(:lane),
          column.(:account),
          column.(:data),
          column.(:envelope)
        ],
        log: false
      )

    %{events: written, duplicate_events: length(rows) - written}
  end
end
