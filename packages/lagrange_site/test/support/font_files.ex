defmodule LagrangeFonts.TestSupport.FontFiles do
  @moduledoc """
  Minimal OpenType files built in memory, for the licence reader's tests.

  Copied, not imported, from the hosted-font contract test: a contract file is
  frozen and private to its own module, and the property test needs the same
  builder with every knob exposed, `woff2/1` included.

  Two tables only, `OS/2` and `name`, which is all the reader looks at.
  """

  @doc """
  An sfnt with an `OS/2` table carrying `:fs_type` and a `name` table carrying
  nameID 0 (`:copyright`), 1 (`:family`), 2, 13 (`:licence`) and 14
  (`:licence_url`). A `nil` value leaves its record out.
  """
  def font(opts \\ []) do
    names =
      [
        {0, opts[:copyright]},
        {1, Keyword.get(opts, :family, "Roastery Serif")},
        {2, "Regular"},
        {13, opts[:licence]},
        {14, opts[:licence_url]}
      ]
      |> Enum.reject(fn {_id, value} -> is_nil(value) end)

    sfnt([{"OS/2", os2(Keyword.get(opts, :fs_type, 0))}, {"name", name_table(names)}])
  end

  def name_table(names) do
    encoded =
      Enum.map(names, fn {id, value} ->
        {id, :unicode.characters_to_binary(value, :utf8, {:utf16, :big})}
      end)

    count = length(encoded)

    {records, strings, _offset} =
      Enum.reduce(encoded, {<<>>, <<>>, 0}, fn {id, string}, {records, strings, offset} ->
        record = <<3::16, 1::16, 0x0409::16, id::16, byte_size(string)::16, offset::16>>
        {records <> record, strings <> string, offset + byte_size(string)}
      end)

    <<0::16, count::16, 6 + 12 * count::16>> <> records <> strings
  end

  # OS/2 version 0 is 78 bytes; fsType is the uint16 at offset 8.
  def os2(fs_type) do
    head = <<0::16, 500::16, 400::16, 5::16, fs_type::16>>
    head <> :binary.copy(<<0>>, 78 - byte_size(head))
  end

  def sfnt(tables) do
    count = length(tables)
    entry_selector = count |> :math.log2() |> floor()
    search_range = Integer.pow(2, entry_selector) * 16
    directory_size = 12 + 16 * count

    {records, data, _offset} =
      Enum.reduce(tables, {<<>>, <<>>, directory_size}, fn {tag, table},
                                                           {records, data, offset} ->
        padded = pad(table)
        record = <<tag::binary-4, checksum(padded)::32, offset::32, byte_size(table)::32>>
        {records <> record, data <> padded, offset + byte_size(padded)}
      end)

    <<0x00010000::32, count::16, search_range::16, entry_selector::16,
      count * 16 - search_range::16>> <> records <> data
  end

  # WOFF 1.0: https://www.w3.org/TR/WOFF/
  def woff(<<flavor::32, count::16, _search::48, rest::binary>> = sfnt) do
    entries = entries(sfnt, rest, count)
    directory_end = 44 + 20 * count

    {directory, data, total} =
      Enum.reduce(entries, {<<>>, <<>>, directory_end}, fn {tag, sum, table},
                                                           {dir, data, offset} ->
        compressed = :zlib.compress(table)
        stored = if byte_size(compressed) < byte_size(table), do: compressed, else: table

        entry =
          <<tag::binary-4, offset::32, byte_size(stored)::32, byte_size(table)::32, sum::32>>

        padded = pad(stored)
        {dir <> entry, data <> padded, offset + byte_size(padded)}
      end)

    <<"wOFF", flavor::32, total::32, count::16, 0::16, byte_size(sfnt)::32, 1::16, 0::16, 0::32,
      0::32, 0::32, 0::32, 0::32>> <> directory <> data
  end

  # WOFF2: https://www.w3.org/TR/WOFF2/ -- known tags by index, null transform
  # (OS/2 and name are never transformed), one Brotli stream, lengths as
  # UIntBase128.
  @known %{"OS/2" => 6, "name" => 5}

  def woff2(<<flavor::32, count::16, _search::48, rest::binary>> = sfnt) do
    entries = entries(sfnt, rest, count)

    directory =
      for {tag, _sum, table} <- entries, into: <<>> do
        <<Map.fetch!(@known, tag)>> <> base128(byte_size(table))
      end

    {:ok, stream} = :brotli.encode(Enum.map_join(entries, &elem(&1, 2)))
    stream = IO.iodata_to_binary(stream)
    body = directory <> pad(stream)
    total = 48 + byte_size(body)

    <<"wOF2", flavor::32, total::32, count::16, 0::16, byte_size(sfnt)::32, byte_size(stream)::32,
      1::16, 0::16, 0::32, 0::32, 0::32, 0::32, 0::32>> <> body
  end

  defp entries(sfnt, rest, count) do
    for index <- 0..(count - 1) do
      <<tag::binary-4, sum::32, offset::32, length::32>> = binary_part(rest, index * 16, 16)
      {tag, sum, binary_part(sfnt, offset, length)}
    end
  end

  def base128(value) when value < 0x80, do: <<value>>

  def base128(value) do
    {head, last} = {Bitwise.bsr(value, 7), Bitwise.band(value, 0x7F)}
    continued(head) <> <<last>>
  end

  defp continued(0), do: <<>>

  defp continued(value) do
    continued(Bitwise.bsr(value, 7)) <> <<Bitwise.bor(0x80, Bitwise.band(value, 0x7F))>>
  end

  defp pad(binary) do
    case rem(byte_size(binary), 4) do
      0 -> binary
      remainder -> binary <> :binary.copy(<<0>>, 4 - remainder)
    end
  end

  defp checksum(padded) do
    for(<<word::32 <- padded>>, reduce: 0, do: (sum -> rem(sum + word, 0x1_0000_0000)))
  end
end
