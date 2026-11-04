defmodule Lagrange.Engine.RunArchive do
  @moduledoc """
  A finished run's whole event stream in object storage, and the compaction
  of its rows that the archive makes safe (`agents/FR-431`).

  The archive is gzipped JSON lines under `Lagrange.Engine.Store.run_archive_key/2`,
  one event per line in `seq` order. It is written and read back by size before
  any row changes; a run whose archive cannot be written stays as it was.
  """
  @moduledoc tier: :public
  alias Lagrange.Engine
  alias Lagrange.Engine.Run
  alias Lagrange.Engine.RunArchive.Lines
  alias Lagrange.Engine.RunEvent
  alias Lagrange.Engine.RunEvent.Compaction
  alias Lagrange.Engine.Store

  @system [authorize?: false]

  @doc """
  Archives `run`'s events, then cuts their file bodies and records the run as
  archived, in one transaction. The run's `:events_archived` metadata is how many
  events the archive holds. `opts` go to the object store.
  """
  @spec compact(Run.t(), keyword()) :: {:ok, Run.t()} | {:error, term()}
  def compact(%Run{} = run, opts \\ []) do
    with {:ok, events} <- write(run, opts) do
      Ash.transact([RunEvent, Run], fn ->
        with :ok <- cut(events),
             {:ok, run} <- Engine.note_events_archived(run, @system),
             do: Ash.Resource.put_metadata(run, :events_archived, length(events))
      end)
    end
  end

  @doc "Writes `run`'s events to its archive and reads the object back by size."
  @spec write(Run.t(), keyword()) :: {:ok, [RunEvent.t()]} | {:error, term()}
  def write(%Run{} = run, opts \\ []) do
    written = :counters.new(1, [])

    with {:ok, key} <- Store.run_archive_key(run.tenant_id, run.id),
         {:ok, events} <- Engine.list_events_for_run(run.id, @system),
         :ok <-
           Store.put_stream(
             key,
             encode(events, written),
             "application/gzip",
             Keyword.put_new(opts, :kind, :run_archive)
           ),
         {:ok, %{byte_size: stored}} <- Store.head(key, opts),
         :ok <- same_size(stored, :counters.get(written, 1)) do
      {:ok, events}
    end
  end

  @doc "`run`'s archived events, in `seq` order."
  @spec read(Run.t() | %{tenant_id: term(), id: term()}, keyword()) ::
          {:ok, [RunEvent.t()]} | {:error, term()}
  def read(%{tenant_id: tenant_id, id: run_id}, opts \\ []) do
    with {:ok, key} <- Store.run_archive_key(tenant_id, run_id),
         {:ok, {:ok, rows}} <- Store.stream_to(key, Lines.new(), opts) do
      {:ok, Enum.map(rows, &event(&1, run_id))}
    else
      {:ok, {:error, reason}} -> {:error, reason}
      error -> error
    end
  rescue
    error in [ErlangError, ArgumentError] -> {:error, {:archive_unreadable, error}}
  end

  defp cut(events) do
    events
    |> Enum.filter(&Compaction.cuts?/1)
    |> Enum.reduce_while(:ok, fn event, :ok ->
      case Engine.compact_run_event(event, @system) do
        {:ok, _event} -> {:cont, :ok}
        {:error, error} -> {:halt, {:error, error}}
      end
    end)
  end

  defp same_size(written, written), do: :ok
  defp same_size(stored, written), do: {:error, {:archive_size_mismatch, written, stored}}

  defp encode(events, written) do
    Stream.transform(
      events,
      &gzip/0,
      fn event, z -> {deflated(z, line(event), :none, written), z} end,
      fn z -> {deflated(z, [], :finish, written), z} end,
      &:zlib.close/1
    )
  end

  defp gzip do
    z = :zlib.open()
    :ok = :zlib.deflateInit(z, :default, :deflated, 31, 8, :default)
    z
  end

  defp deflated(z, data, flush, written) do
    case z |> :zlib.deflate(data, flush) |> IO.iodata_to_binary() do
      "" ->
        []

      bytes ->
        :counters.add(written, 1, byte_size(bytes))
        [bytes]
    end
  end

  defp line(event) do
    [
      Jason.encode_to_iodata!(%{
        id: event.id,
        seq: event.seq,
        kind: event.kind,
        stage_id: event.stage_id,
        payload: event.payload,
        occurred_at: event.occurred_at,
        inserted_at: event.inserted_at
      }),
      ?\n
    ]
  end

  defp event(row, run_id) do
    %RunEvent{
      id: row["id"],
      run_id: run_id,
      seq: row["seq"],
      kind: String.to_existing_atom(row["kind"]),
      stage_id: row["stage_id"],
      payload: row["payload"],
      occurred_at: datetime(row["occurred_at"]),
      inserted_at: datetime(row["inserted_at"])
    }
  end

  defp datetime(nil), do: nil

  defp datetime(text) do
    {:ok, at, _offset} = DateTime.from_iso8601(text)
    at
  end
end
