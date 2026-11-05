defmodule LagrangeWebKit.Download do
  @moduledoc """
  How every file leaves the platform for a person (`assets/FR-023`): the
  disposition carrying its name, one body streamed whole or as one byte range
  (`assets/FR-018`), and a STORE/Zip64 archive written as it streams
  (`assets/FR-019`).
  """
  @moduledoc tier: :public
  import Plug.Conn

  alias LagrangeWebKit.Download.ByteRange
  alias LagrangeWebKit.Download.ChunkedResponse
  alias LagrangeWebKit.Download.Zip
  alias LagrangeWebKit.Download.ZipSink

  @type writer :: (Collectable.t() -> {:ok, ZipSink.t()} | term())

  @doc """
  An RFC 6266 disposition: an ASCII `filename` fallback and the name in UTF-8
  as `filename*`. The name is person-chosen and travels in a header, so no
  byte of it can end the header or the quoted string.
  """
  @spec disposition(:attachment | :inline, String.t()) :: String.t()
  def disposition(kind, filename) when kind in [:attachment, :inline] do
    fallback = String.replace(filename, ~r/[^\x20-\x7E]|["\\]/u, "_")

    ~s(#{kind}; filename="#{fallback}"; filename*=UTF-8''#{encode(filename)})
  end

  defp encode(name) do
    URI.encode(name, &(&1 in ?a..?z or &1 in ?A..?Z or &1 in ?0..?9 or &1 in ~c"!#$&+-.^_`|~"))
  end

  @doc """
  Sends `size` bytes under `etag` from `stream`, which takes a sink and
  `range:` options as an object store's `stream_to/3` does: `200` whole,
  `206` for one range, `416` for a range past the end. `:error` when the read
  fails before the first byte, so the caller answers its own refusal.
  """
  @spec send_stream(Plug.Conn.t(), String.t(), non_neg_integer(), (Collectable.t(), keyword() ->
                                                                     term())) ::
          {:ok, Plug.Conn.t()} | :error
  def send_stream(conn, etag, size, stream) do
    conn = put_resp_header(conn, "accept-ranges", "bytes")

    case ByteRange.requested(conn, etag, size) do
      :unsatisfiable ->
        {:ok, unsatisfiable(conn, size)}

      :full ->
        sent(conn, size, stream.(%ChunkedResponse{conn: conn, status: 200}, []))

      first..last//1 = range ->
        conn = put_resp_header(conn, "content-range", "bytes #{first}-#{last}/#{size}")
        sent(conn, size, stream.(%ChunkedResponse{conn: conn, status: 206}, range: range))
    end
  end

  defp sent(_conn, _size, {:ok, %Plug.Conn{} = sent}), do: {:ok, sent}
  defp sent(conn, size, {:error, :range_not_satisfiable}), do: {:ok, unsatisfiable(conn, size)}
  defp sent(_conn, _size, _error), do: :error

  defp unsatisfiable(conn, size) do
    conn
    |> put_resp_content_type("text/plain")
    |> put_resp_header("content-range", "bytes */#{size}")
    |> send_resp(416, "Range not satisfiable.")
  end

  @doc """
  Streams `items` as the archive `filename`. `open` is asked for each item as
  its turn comes, answering its name in the archive and the writer that
  streams its bytes into a sink, or `:skip` to leave it out. A writer that
  fails, or a client that goes away, ends the response where it stands.
  """
  @spec send_zip(Plug.Conn.t(), String.t(), Enumerable.t(), (term() ->
                                                               {:ok, String.t(), writer()}
                                                               | :skip)) :: Plug.Conn.t()
  def send_zip(conn, filename, items, open) do
    conn =
      conn
      |> put_resp_content_type("application/zip", nil)
      |> put_resp_header("x-content-type-options", "nosniff")
      |> put_resp_header("content-disposition", disposition(:attachment, filename))
      |> put_resp_header("cache-control", "private, no-store")
      |> send_chunked(200)

    result =
      Enum.reduce_while(items, {conn, Zip.new()}, fn item, {conn, zip} ->
        with {:ok, name, writer} <- open.(item),
             {:ok, conn, zip} <- add_entry(conn, zip, name, writer) do
          {:cont, {conn, zip}}
        else
          :skip -> {:cont, {conn, zip}}
          :error -> {:halt, {:stopped, conn}}
        end
      end)

    case result do
      {:stopped, conn} -> conn
      {conn, zip} -> finish(conn, zip)
    end
  end

  defp add_entry(conn, zip, name, writer) do
    {head, zip} = Zip.entry_start(zip, name)

    with {:ok, conn} <- chunk(conn, head),
         {:ok, %ZipSink{conn: conn, zip: zip}} <- writer.(%ZipSink{conn: conn, zip: zip}),
         {tail, zip} = Zip.entry_end(zip),
         {:ok, conn} <- chunk(conn, tail) do
      {:ok, conn, zip}
    else
      _closed_or_unreadable -> :error
    end
  catch
    :closed -> :error
  end

  defp finish(conn, zip) do
    case chunk(conn, Zip.finish(zip)) do
      {:ok, conn} -> conn
      {:error, _closed} -> conn
    end
  end
end
