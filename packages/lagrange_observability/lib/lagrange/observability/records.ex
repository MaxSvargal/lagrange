defmodule Lagrange.Observability.Records do
  @moduledoc """
  The kept batches' records read back for the console
  (`monitoring-console/FR-003`, `FR-004`, `FR-005`, `FR-009`): the event
  records of given envelope kinds in a range, and each metric name's and
  event kind's record count and last time.
  """
  @moduledoc tier: :internal

  @type event :: %{
          at: DateTime.t(),
          kind: String.t(),
          source_id: String.t(),
          data: map(),
          repo: String.t() | nil,
          change: String.t() | nil,
          task: String.t() | nil,
          lane: String.t() | nil,
          account: String.t() | nil,
          envelope: map()
        }

  @doc "The event records whose envelope kind is in `kinds`, sent between `from` and `to`, oldest first."
  @spec events([String.t()], {DateTime.t(), DateTime.t()}) :: [event()]
  def events(kinds, {from, to}) do
    %{rows: rows} =
      query!(
        """
        SELECT b.seq, b.source_id, r
        FROM observability_batches b, jsonb_array_elements(b.payload -> 'records') r
        WHERE b.seq >= $1 AND b.seq < $2
          AND r ->> 'kind' = 'event' AND r -> 'envelope' ->> 'kind' = ANY($3)
        ORDER BY b.seq
        """,
        [micros(from), micros(to), kinds]
      )

    for [seq, source_id, record] <- rows do
      envelope = record["envelope"] || %{}

      %{
        at: at(envelope["at"], seq),
        kind: envelope["kind"],
        source_id: Ecto.UUID.cast!(source_id),
        data: envelope["data"] || %{},
        repo: dimension(record, envelope, "repo"),
        change: dimension(record, envelope, "change"),
        task: dimension(record, envelope, "task"),
        lane: dimension(record, envelope, "lane"),
        account: dimension(record, envelope, "account"),
        envelope: envelope
      }
    end
  end

  @doc """
  The count and last time of the records sent between `from` and `to`,
  keyed `{:metric, name}` or `{:event, kind}`.
  """
  @spec counts({DateTime.t(), DateTime.t()}) :: %{
          {:metric | :event, String.t()} => %{count: pos_integer(), last: DateTime.t()}
        }
  def counts({from, to}) do
    %{rows: rows} =
      query!(
        """
        SELECT r ->> 'kind', coalesce(r ->> 'name', r -> 'envelope' ->> 'kind'), count(*), max(b.seq)
        FROM observability_batches b, jsonb_array_elements(b.payload -> 'records') r
        WHERE b.seq >= $1 AND b.seq < $2 AND r ->> 'kind' IN ('metric', 'event')
        GROUP BY 1, 2
        """,
        [micros(from), micros(to)]
      )

    for [kind, name, count, seq] <- rows, is_binary(name), into: %{} do
      {{String.to_existing_atom(kind), name},
       %{count: count, last: DateTime.from_unix!(seq, :microsecond)}}
    end
  end

  defp dimension(record, envelope, key), do: record[key] || envelope[key]

  defp at(text, seq) when is_binary(text) do
    case DateTime.from_iso8601(text) do
      {:ok, at, _offset} -> at
      _error -> DateTime.from_unix!(seq, :microsecond)
    end
  end

  defp at(_text, seq), do: DateTime.from_unix!(seq, :microsecond)

  defp micros(at), do: DateTime.to_unix(at, :microsecond)

  defp query!(sql, params), do: Lagrange.Resource.repo().query!(sql, params)
end
