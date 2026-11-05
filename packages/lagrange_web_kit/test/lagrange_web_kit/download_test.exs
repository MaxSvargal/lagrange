defmodule LagrangeWebKit.DownloadTest do
  use ExUnit.Case, async: true

  import Plug.Conn
  import Plug.Test

  alias LagrangeWebKit.Download
  alias LagrangeWebKit.Download.ByteRange
  alias LagrangeWebKit.Download.Zip

  @body "0123456789"

  defp stream(body) do
    fn sink, opts ->
      bytes =
        case Keyword.get(opts, :range) do
          nil -> body
          first..last//1 -> binary_part(body, first, last - first + 1)
        end

      {:ok, Enum.into([bytes], sink)}
    end
  end

  defp ranged(range, if_range \\ nil) do
    conn = conn(:get, "/") |> put_req_header("range", range)
    if if_range, do: put_req_header(conn, "if-range", if_range), else: conn
  end

  describe "disposition/2" do
    test "an ASCII name travels in both parameters" do
      assert Download.disposition(:attachment, "a.png") ==
               ~s(attachment; filename="a.png"; filename*=UTF-8''a.png)
    end

    test "a non-ASCII name keeps its bytes in filename* only" do
      value =
        Download.disposition(
          :inline,
          "\u{043E}\u{0431}\u{043B}\u{043E}\u{0436}\u{043A}\u{0430}.png"
        )

      assert value =~ ~s(inline; filename="_______.png")
      [_, encoded] = Regex.run(~r/filename\*=UTF-8''(.+)\z/, value)
      assert URI.decode(encoded) == "\u{043E}\u{0431}\u{043B}\u{043E}\u{0436}\u{043A}\u{0430}.png"
    end

    test "a quote, a backslash and a line break cannot end the header" do
      value = Download.disposition(:attachment, "a\"b\\c\r\nd")
      refute value =~ "\r"
      refute value =~ "\n"
      assert value =~ ~s(filename="a_b_c__d")
    end
  end

  describe "ByteRange.requested/3" do
    test "no range is the whole object" do
      assert ByteRange.requested(conn(:get, "/"), "e", 10) == :full
    end

    test "one range, an open range and a suffix" do
      assert ByteRange.requested(ranged("bytes=2-4"), "e", 10) == 2..4
      assert ByteRange.requested(ranged("bytes=7-"), "e", 10) == 7..9
      assert ByteRange.requested(ranged("bytes=-3"), "e", 10) == 7..9
      assert ByteRange.requested(ranged("bytes=5-99"), "e", 10) == 5..9
    end

    test "a range past the end is unsatisfiable" do
      assert ByteRange.requested(ranged("bytes=10-"), "e", 10) == :unsatisfiable
      assert ByteRange.requested(ranged("bytes=-0"), "e", 10) == :unsatisfiable
    end

    test "several ranges, another unit, a malformed range or a stale If-Range ask for the whole" do
      assert ByteRange.requested(ranged("bytes=0-1,3-4"), "e", 10) == :full
      assert ByteRange.requested(ranged("items=0-1"), "e", 10) == :full
      assert ByteRange.requested(ranged("bytes=4-2"), "e", 10) == :full
      assert ByteRange.requested(ranged("bytes=0-1", ~s("old")), ~s("new"), 10) == :full
      assert ByteRange.requested(ranged("bytes=0-1", ~s("new")), ~s("new"), 10) == 0..1
    end
  end

  describe "send_stream/4" do
    test "the whole object is a 200 that accepts ranges" do
      {:ok, conn} = Download.send_stream(conn(:get, "/"), "e", 10, stream(@body))
      assert conn.status == 200
      assert conn.resp_body == @body
      assert get_resp_header(conn, "accept-ranges") == ["bytes"]
    end

    test "one range is a 206 naming its bytes" do
      {:ok, conn} = Download.send_stream(ranged("bytes=2-4"), "e", 10, stream(@body))
      assert conn.status == 206
      assert conn.resp_body == "234"
      assert get_resp_header(conn, "content-range") == ["bytes 2-4/10"]
    end

    test "a range past the end is a 416 that names the size" do
      {:ok, conn} = Download.send_stream(ranged("bytes=10-"), "e", 10, stream(@body))
      assert conn.status == 416
      assert get_resp_header(conn, "content-range") == ["bytes */10"]
    end

    test "a store that refuses the range answers 416" do
      refusing = fn _sink, _opts -> {:error, :range_not_satisfiable} end
      {:ok, conn} = Download.send_stream(ranged("bytes=2-4"), "e", 10, refusing)
      assert conn.status == 416
    end

    test "a read that fails before the first byte leaves the refusal to the caller" do
      failing = fn _sink, _opts -> {:error, :not_found} end
      assert Download.send_stream(conn(:get, "/"), "e", 10, failing) == :error
    end
  end

  describe "send_zip/4" do
    test "streams each item and skips the ones open leaves out" do
      conn =
        Download.send_zip(conn(:get, "/"), "out.zip", ["a.txt", "skip", "b.txt"], fn
          "skip" -> :skip
          name -> {:ok, name, &{:ok, Enum.into([name <> " body"], &1)}}
        end)

      assert conn.status == 200
      assert get_resp_header(conn, "content-type") == ["application/zip"]
      assert get_resp_header(conn, "x-content-type-options") == ["nosniff"]
      assert [disposition] = get_resp_header(conn, "content-disposition")
      assert disposition =~ ~s(attachment; filename="out.zip")

      {:ok, files} = :zip.unzip(conn.resp_body, [:memory])
      assert Enum.sort(files) == [{~c"a.txt", "a.txt body"}, {~c"b.txt", "b.txt body"}]
    end

    test "a writer that fails ends the archive where it stands" do
      conn =
        Download.send_zip(conn(:get, "/"), "out.zip", ["a.txt"], fn name ->
          {:ok, name, fn _sink -> {:error, :gone} end}
        end)

      assert conn.status == 200
      assert {:error, _} = :zip.unzip(conn.resp_body, [:memory])
    end
  end

  describe "Zip" do
    test "the state holds one record per entry, never the bytes" do
      chunk = :binary.copy("x", 65_536)
      {_head, zip} = Zip.entry_start(Zip.new(), "big.bin")
      {_data, small} = Zip.entry_data(zip, chunk)
      big = Enum.reduce(1..50, small, fn _, acc -> acc |> Zip.entry_data(chunk) |> elem(1) end)
      assert :erts_debug.size(big) == :erts_debug.size(small)
    end

    test "a time before 1980 is written as the DOS epoch" do
      zip = Zip.new(~U[1970-01-01 00:00:00Z])
      assert zip.dos == {0, 0x21}
    end
  end
end
