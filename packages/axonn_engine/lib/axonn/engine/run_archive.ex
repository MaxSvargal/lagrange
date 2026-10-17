defmodule Axonn.Engine.RunArchive do
  @moduledoc """
  A finished run's whole event stream in object storage, and the compaction
  of its rows that the archive makes safe (`agents/FR-431`).

  The archive is gzipped JSON lines under `Axonn.Engine.Store.run_archive_key/2`,
  one event per line in `seq` order. It is written and read back by size before
  any row changes; a run whose archive cannot be written stays as it was.
  """
  alias Axonn.Engine
  alias Axonn.Engine.Run
  alias Axonn.Engine.RunEvent
  alias Axonn.Engine.RunEvent.Compaction
  alias Axonn.Engine.Store

  @system [authorize?: false]

  @doc """
  Archives `run`'s events, then cuts their file bodies and records the run as
  archived, in one transaction. `opts` go to the object store.
  """
  @spec compact(Run.t(), keyword()) :: {:ok, Run.t()} | {:error, term()}
  def compact(%Run{} = run, opts \\ []) do
    with {:ok, events} <- write(run, opts) do
      Ash.transact([RunEvent, Run], fn ->
        with :ok <- cut(events),
             {:ok, run} <- Engine.note_events_archived(run, @system),
             do: run
      end)
    end
  end

  @doc "Writes `run`'s events to its archive and reads the object back by size."
  @spec write(Run.t(), keyword()) :: {:ok, [RunEvent.t()]} | {:error, term()}
  def write(%Run{} = run, opts \\ []) do
    with {:ok, key} <- Store.run_archive_key(run.tenant_id, run.id),
         {:ok, events} <- Engine.list_events_for_run(run.id, @system),
         body = encode(events),
         :ok <- Store.put(key, body, "application/gzip", opts),
         {:ok, %{body: stored}} <- Store.get(key, opts),
         :ok <- same_size(stored, body) do
      {:ok, events}
    end
  end

  @doc "`run`'s archived events, in `seq` order."
  @spec read(Run.t() | %{tenant_id: term(), id: term()}, keyword()) ::
          {:ok, [RunEvent.t()]} | {:error, term()}
  def read(%{tenant_id: tenant_id, id: run_id}, opts \\ []) do
    with {:ok, key} <- Store.run_archive_key(tenant_id, run_id),
         {:ok, %{body: body}} <- Store.get(key, opts) do
      decode(body, run_id)
    end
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

  defp same_size(stored, body) when byte_size(stored) == byte_size(body), do: :ok

  defp same_size(stored, body),
    do: {:error, {:archive_size_mismatch, byte_size(body), byte_size(stored)}}

  defp encode(events) do
    events
    |> Enum.map(fn event ->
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
    end)
    |> :zlib.gzip()
  end

  defp decode(body, run_id) do
    body
    |> :zlib.gunzip()
    |> String.split("\n", trim: true)
    |> Enum.reduce_while({:ok, []}, fn line, {:ok, acc} ->
      case Jason.decode(line) do
        {:ok, row} -> {:cont, {:ok, [event(row, run_id) | acc]}}
        {:error, error} -> {:halt, {:error, error}}
      end
    end)
    |> case do
      {:ok, events} -> {:ok, Enum.reverse(events)}
      error -> error
    end
  rescue
    error in [ErlangError, ArgumentError] -> {:error, {:archive_unreadable, error}}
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
