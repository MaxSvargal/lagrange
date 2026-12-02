defmodule Lagrange.Observability.Ingest do
  @moduledoc """
  The ingest route (`observability/FR-015`, `FR-024`): `POST metrics` and
  `POST logs` with OTLP/HTTP JSON under a source's bearer token. The token
  is the source; the batch's sequence is `x-lagrange-sequence`, or the
  receive time when absent. A batch is refused only for its token or its
  size; anything else the token asks for is refused as a read. A gzip body
  is inflated up to the limit (`FR-030`). Each answered batch is one `info`
  line without its records, and nothing below `info` is logged while it is
  written (`FR-031`).
  """
  @moduledoc tier: :public
  @behaviour Plug

  import Plug.Conn

  require Ash.Query
  require Logger

  alias Lagrange.Observability.Batch
  alias Lagrange.Observability.Events
  alias Lagrange.Observability.Fold
  alias Lagrange.Observability.Lanes
  alias Lagrange.Observability.Otlp
  alias Lagrange.Observability.Partitions
  alias Lagrange.Observability.Runs
  alias Lagrange.Observability.Source
  alias Lagrange.Observability.State

  @default_limit 1_048_576
  @max_seq 9_223_372_036_854_775_807

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(conn, _opts), do: quietly(fn -> handle(conn) end)

  defp handle(conn) do
    with {:ok, source} <- authenticate(conn),
         {:ok, kind} <- route(conn) do
      case body(conn, limit()) do
        {:ok, body, bytes} ->
          {conn, records, seq} = receive_batch(conn, source, kind, body)
          logged(conn, source.name, kind, seq, records, bytes)

        {:error, status, message} ->
          received(source, DateTime.utc_now(), 0, 0)

          conn
          |> answer(status, %{error: message})
          |> logged(source.name, kind, nil, 0, 0)
      end
    else
      {:error, status, message} ->
        conn
        |> answer(status, %{error: message})
        |> logged(nil, nil, nil, 0, 0)
    end
  end

  defp quietly(fun) do
    previous = Logger.get_process_level(self())

    if Logger.compare_levels(previous || Logger.level(), :info) == :lt do
      Logger.put_process_level(self(), :info)

      try do
        fun.()
      after
        if previous,
          do: Logger.put_process_level(self(), previous),
          else: Logger.delete_process_level(self())
      end
    else
      fun.()
    end
  end

  defp logged(conn, source, route, seq, records, bytes) do
    seq = seq || List.first(get_req_header(conn, "x-lagrange-sequence"), "-")

    Logger.info(
      "observe batch source=#{source || "-"} route=#{route || "-"} seq=#{seq} " <>
        "records=#{records} bytes=#{bytes} status=#{conn.status}"
    )

    conn
  end

  defp limit, do: Lagrange.Config.get_env(:lagrange_observability, :ingest_limit, @default_limit)

  defp authenticate(conn) do
    with ["Bearer " <> token] <- get_req_header(conn, "authorization"),
         %Source{revoked_at: nil} = source <- lookup(token) do
      {:ok, source}
    else
      _ -> {:error, 401, "missing, unknown or revoked source token"}
    end
  end

  defp lookup(token) do
    hash = Source.hash(token)

    Source
    |> Ash.Query.filter(token_hash == ^hash)
    |> Ash.read_one!(authorize?: false)
  end

  defp route(%{method: "POST", path_info: ["metrics"]}), do: {:ok, :metrics}
  defp route(%{method: "POST", path_info: ["logs"]}), do: {:ok, :logs}
  defp route(_conn), do: {:error, 403, "a source token only writes metrics and logs"}

  defp body(conn, limit) do
    case conn.body_params do
      %Plug.Conn.Unfetched{} -> read(conn, limit)
      %{} = parsed when map_size(parsed) > 0 -> sized(conn, parsed, limit)
      _empty -> read(conn, limit)
    end
  end

  defp sized(conn, parsed, limit) do
    size =
      with [length] <- get_req_header(conn, "content-length"),
           {size, ""} <- Integer.parse(length) do
        size
      else
        _ -> byte_size(JSON.encode!(parsed))
      end

    if size > limit, do: too_large(limit), else: {:ok, parsed, size}
  end

  defp read(conn, limit) do
    case get_req_header(conn, "content-encoding") do
      ["gzip"] -> inflate(conn, limit)
      _plain -> read_plain(conn, limit)
    end
  end

  defp read_plain(conn, limit) do
    case read_body(conn, length: limit) do
      {:ok, raw, _conn} -> parse(raw)
      {:more, _partial, _conn} -> too_large(limit)
      {:error, _reason} -> {:error, 400, "the body could not be read"}
    end
  end

  @chunk 65_536

  defp inflate(conn, limit) do
    zlib = :zlib.open()

    try do
      :ok = :zlib.inflateInit(zlib, 31)
      inflate(conn, zlib, limit, [], 0)
    after
      :zlib.close(zlib)
    end
  end

  defp inflate(conn, zlib, limit, acc, size) do
    case read_body(conn, length: @chunk, read_length: @chunk) do
      {status, chunk, conn} when status in [:ok, :more] ->
        case inflate_chunk(zlib, :zlib.safeInflate(zlib, chunk), limit, acc, size) do
          {:ok, acc, size} when status == :more -> inflate(conn, zlib, limit, acc, size)
          {:ok, acc, _size} -> parse(IO.iodata_to_binary(acc))
          :too_large -> too_large(limit)
        end

      {:error, _reason} ->
        {:error, 400, "the body could not be read"}
    end
  rescue
    ErlangError -> {:error, 400, "the gzip body could not be inflated"}
  end

  defp inflate_chunk(zlib, {status, out}, limit, acc, size) do
    size = size + IO.iodata_length(out)

    cond do
      size > limit ->
        :too_large

      status == :continue ->
        inflate_chunk(zlib, :zlib.safeInflate(zlib, []), limit, [acc, out], size)

      true ->
        {:ok, [acc, out], size}
    end
  end

  defp parse(raw) do
    case JSON.decode(raw) do
      {:ok, %{} = map} -> {:ok, map, byte_size(raw)}
      _ -> {:error, 400, "the body is not an OTLP JSON object"}
    end
  end

  defp too_large(limit), do: {:error, 413, "the batch is larger than the limit of #{limit} bytes"}

  defp receive_batch(conn, source, kind, body) do
    now = DateTime.utc_now()
    seq = sequence(conn, now)

    records =
      if replayed?(source, seq) do
        received(source, now, 0, 0)
        0
      else
        decoded = Otlp.decode(kind, body, source.id)
        events = keep(source, kind, seq, decoded, now)

        received(source, now, decoded.dropped, decoded.unnamed)

        :telemetry.execute(
          [:lagrange, :ingest, :batch],
          Map.merge(
            %{batches: 1, dropped_attributes: decoded.dropped, unnamed: decoded.unnamed},
            events
          ),
          %{source: source.name}
        )

        length(decoded.records)
      end

    {answer(conn, 200, %{}), records, seq}
  end

  @no_events %{events: 0, duplicate_events: 0}

  defp keep(source, kind, seq, decoded, now) do
    if Partitions.kept?(seq, now) do
      Lagrange.Resource.repo().transaction(fn ->
        Batch
        |> Ash.Changeset.for_create(
          :receive,
          %{
            source_id: source.id,
            seq: seq,
            payload: %{"kind" => Atom.to_string(kind), "records" => decoded.records},
            dropped_attributes: decoded.dropped
          },
          authorize?: false
        )
        |> Ash.create()
        |> case do
          {:ok, _batch} -> Events.put(source.id, seq, decoded.records, now)
          {:error, error} -> Lagrange.Resource.repo().rollback(error)
        end
      end)
      |> case do
        {:ok, events} ->
          put_states(source, decoded.records)
          Lanes.put(source, decoded.records)
          Runs.put(source, decoded.records)
          events

        {:error, error} ->
          if replayed?(source, seq), do: @no_events, else: raise(error)
      end
    else
      {:ok, events} =
        Lagrange.Resource.repo().transaction(fn ->
          Fold.fold_late(source, seq, decoded.records)
          Events.put(source.id, seq, decoded.records, now)
        end)

      events
    end
  end

  defp at(%{"time" => nanos}) when is_integer(nanos) and nanos > 0,
    do: DateTime.from_unix!(nanos, :nanosecond)

  defp at(_record), do: nil

  defp put_states(source, records) do
    for %{"kind" => "state", "subject" => subject, "value" => %{} = value} = record <- records,
        [kind, key] <- [String.split(subject, "/", parts: 2)],
        kind != "" and key != "" do
      State
      |> Ash.Changeset.for_create(
        :put,
        %{
          subject_kind: kind,
          subject_key: key,
          value: value,
          source_id: source.id,
          at: at(record)
        },
        authorize?: false
      )
      |> Ash.create()
    end

    :ok
  end

  defp replayed?(source, seq) do
    Batch
    |> Ash.Query.filter(source_id == ^source.id and seq == ^seq)
    |> Ash.exists?(authorize?: false)
  end

  defp received(source, now, dropped, unnamed) do
    source
    |> Ash.Changeset.for_update(
      :received,
      %{last_received_at: now, dropped: dropped, unnamed: unnamed},
      authorize?: false
    )
    |> Ash.update!()
  end

  defp sequence(conn, now) do
    with [text] <- get_req_header(conn, "x-lagrange-sequence"),
         {seq, ""} when seq in 0..@max_seq <- Integer.parse(text) do
      seq
    else
      _ -> DateTime.to_unix(now, :microsecond)
    end
  end

  defp answer(conn, status, body) do
    conn
    |> put_resp_content_type("application/json")
    |> send_resp(status, JSON.encode!(body))
    |> halt()
  end
end
