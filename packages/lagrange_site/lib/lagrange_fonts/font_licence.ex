defmodule LagrangeFonts.FontLicence do
  @moduledoc """
  What a font file says about its own licence.

  Pure: bytes in, `{:ok, facts}` or `{:error, :malformed}` out, never a raise.
  The bytes come from a page nobody vetted, so every length and offset is
  checked before it is followed, and every decompression is capped at the
  size the file declares.

  Reads two tables and nothing else: `name` (nameID 0 copyright, 13 licence
  text, 14 licence URL) and `OS/2` (`fsType`); no glyph is ever decoded, which
  is why WOFF2 needs no reconstruction -- its transforms touch only `glyf`,
  `loca` and `hmtx`.

  The licence is read from the file, never from the page's own footer, since
  the name table is also what the built application's licence file must
  carry. A licence URL alone is enough to identify a licence: some faces
  carry one and no licence text, and a reader that required text would call
  a real open face unstated.
  """
  @moduledoc tier: :public

  import Bitwise

  @type licence :: String.t() | :not_open | :unstated

  @type facts :: %{
          format: :sfnt | :woff | :woff2,
          licence: licence(),
          restricted?: boolean(),
          copyright: String.t() | nil,
          licence_text: String.t() | nil,
          licence_url: String.t() | nil
        }

  # WOFF2's known-table index (https://www.w3.org/TR/WOFF2/#table_dir_format).
  @woff2_tags ~w(cmap head hhea hmtx maxp name OS/2 post) ++
                ["cvt ", "fpgm", "glyf", "loca", "prep", "CFF ", "VORG", "EBDT", "EBLC"] ++
                ~w(gasp hdmx kern LTSH PCLT VDMX vhea vmtx BASE GDEF GPOS GSUB EBSC JSTF MATH) ++
                ["CBDT", "CBLC", "COLR", "CPAL", "SVG ", "sbix", "acnt", "avar", "bdat"] ++
                ~w(bloc bsln cvar fdsc feat fmtx fvar gvar hsty just lcar mort morx opbd prop) ++
                ~w(trak Zapf Silf Glat Gloc Feat Sill)

  @wanted ["name", "OS/2"]

  # A declared length is as untrusted as the bytes it describes. No real font
  # decompresses past this, and a stream that claims to is not one to follow.
  @max_plain 16 * 1024 * 1024

  @doc """
  Reads the licence facts of one face.

  `licence` is `"OFL-1.1"`, `"Apache-2.0"`, `:not_open` (a licence is stated
  and it is neither) or `:unstated` (nameID 13 and 14 are both absent).
  `restricted?` is `OS/2.fsType` bit 1, the only embedding level that forbids
  shipping the face; bits 2 and 3 are permissive.
  """
  @spec read(binary()) :: {:ok, facts()} | {:error, :malformed}
  def read(bytes) when is_binary(bytes) do
    with {:ok, format, tables} <- tables(bytes),
         {:ok, fs_type} <- fs_type(tables["OS/2"]),
         {:ok, names} <- names(tables["name"]) do
      text = names[13]
      url = names[14]

      {:ok,
       %{
         format: format,
         licence: licence(text, url),
         restricted?: (fs_type &&& 0x0002) != 0,
         copyright: names[0],
         licence_text: text,
         licence_url: url
       }}
    else
      _ -> {:error, :malformed}
    end
  end

  def read(_), do: {:error, :malformed}

  # ── the container ────────────────────────────────────────────────────────

  defp tables(<<flavor::binary-4, _::binary>> = bytes)
       when flavor in [<<0x00010000::32>>, "true", "OTTO"],
       do: sfnt_tables(bytes)

  defp tables(<<"wOFF", _::binary>> = bytes), do: woff_tables(bytes)
  defp tables(<<"wOF2", _::binary>> = bytes), do: woff2_tables(bytes)
  defp tables(_), do: :error

  defp sfnt_tables(<<_flavor::32, count::16, _::48, rest::binary>> = bytes)
       when byte_size(rest) >= count * 16 do
    tables =
      for <<tag::binary-4, _sum::32, offset::32, length::32 <- binary_part(rest, 0, count * 16)>>,
          tag in @wanted,
          into: %{},
          do: {tag, slice(bytes, offset, length)}

    {:ok, :sfnt, tables}
  end

  defp sfnt_tables(_), do: :error

  # WOFF 1.0: https://www.w3.org/TR/WOFF/ -- a 44-byte header, then 20 bytes a
  # table; a table is zlib-compressed when its stored length is below its
  # original length, and stored as is otherwise.
  defp woff_tables(
         <<"wOFF", _flavor::32, _length::32, count::16, _::binary-30, rest::binary>> = bytes
       )
       when byte_size(rest) >= count * 20 do
    tables =
      for <<tag::binary-4, offset::32, stored::32, original::32,
            _sum::32 <-
              binary_part(rest, 0, count * 20)>>,
          tag in @wanted,
          into: %{},
          do: {tag, woff_table(slice(bytes, offset, stored), stored, original)}

    {:ok, :woff, tables}
  end

  defp woff_tables(_), do: :error

  defp woff_table(nil, _stored, _original), do: nil
  defp woff_table(data, stored, original) when stored == original, do: data

  defp woff_table(data, stored, original) when stored < original and original <= @max_plain,
    do: inflate(data, original)

  defp woff_table(_data, _stored, _original), do: nil

  # WOFF2: https://www.w3.org/TR/WOFF2/ -- a 48-byte header, a variable-length
  # directory, then ONE Brotli stream holding every table back to back, unpadded,
  # in directory order.
  defp woff2_tables(
         <<"wOF2", flavor::binary-4, _length::32, count::16, _reserved::16, _sfnt_size::32,
           compressed::32, _::binary-24, rest::binary>>
       )
       when flavor != "ttcf" do
    with {:ok, entries, after_directory} <- woff2_directory(rest, count, []),
         stream when is_binary(stream) <- slice(after_directory, 0, compressed),
         total = entries |> Enum.map(&elem(&1, 1)) |> Enum.sum(),
         true <- total <= @max_plain,
         {:ok, plain} <- unbrotli(stream, total),
         true <- byte_size(plain) == total do
      {:ok, :woff2, split(entries, plain)}
    else
      _ -> :error
    end
  end

  defp woff2_tables(_), do: :error

  defp split(entries, plain) do
    {tables, _offset} =
      Enum.reduce(entries, {%{}, 0}, fn {tag, length}, {tables, offset} ->
        {keep(tables, tag, slice(plain, offset, length)), offset + length}
      end)

    tables
  end

  defp keep(tables, tag, table) when tag in @wanted, do: Map.put(tables, tag, table)
  defp keep(tables, _tag, _table), do: tables

  defp woff2_directory(rest, 0, entries), do: {:ok, Enum.reverse(entries), rest}

  defp woff2_directory(<<flags, rest::binary>>, count, entries) do
    with {:ok, tag, rest} <- woff2_tag(flags &&& 0x3F, rest),
         {:ok, original, rest} <- base128(rest),
         {:ok, length, rest} <- woff2_length(tag, flags >>> 6, original, rest) do
      woff2_directory(rest, count - 1, [{tag, length} | entries])
    end
  end

  defp woff2_directory(_, _, _), do: :error

  defp woff2_tag(63, <<tag::binary-4, rest::binary>>), do: {:ok, tag, rest}
  defp woff2_tag(63, _), do: :error
  defp woff2_tag(index, rest), do: {:ok, Enum.at(@woff2_tags, index), rest}

  # A transformed table carries its transformed length; the stream holds that
  # many bytes of it. For glyf and loca, version 0 IS the transform; for every
  # other table version 0 is the null transform.
  defp woff2_length(tag, 0, _original, rest) when tag in ["glyf", "loca"], do: base128(rest)

  defp woff2_length(tag, _version, original, rest) when tag in ["glyf", "loca"],
    do: {:ok, original, rest}

  defp woff2_length(_tag, 0, original, rest), do: {:ok, original, rest}
  defp woff2_length(_tag, _version, _original, rest), do: base128(rest)

  # UIntBase128: at most five bytes, no leading zero byte, no overflow past 32 bits.
  defp base128(<<0x80, _::binary>>), do: :error
  defp base128(bytes), do: base128(bytes, 0, 0)

  defp base128(_bytes, _value, 5), do: :error
  defp base128(<<>>, _value, _read), do: :error
  defp base128(_bytes, value, _read) when (value &&& 0xFE000000) != 0, do: :error

  defp base128(<<byte, rest::binary>>, value, read) do
    value = value <<< 7 ||| (byte &&& 0x7F)
    if (byte &&& 0x80) == 0, do: {:ok, value, rest}, else: base128(rest, value, read + 1)
  end

  # ── bounded decompression ────────────────────────────────────────────────

  # Inflates to at most `limit` bytes. A stream that wants more is not the table
  # its directory declared, and a caller that trusted the declaration would be
  # the one a small file exhausts.
  defp inflate(data, limit) do
    z = :zlib.open()

    try do
      :ok = :zlib.inflateInit(z)
      inflate_loop(z, :zlib.safeInflate(z, data), [], 0, limit)
    catch
      _kind, _reason -> nil
    after
      :zlib.close(z)
    end
  end

  defp inflate_loop(z, {:continue, out}, acc, size, limit) do
    size = size + IO.iodata_length(out)

    if size > limit,
      do: nil,
      else: inflate_loop(z, :zlib.safeInflate(z, []), [acc | out], size, limit)
  end

  defp inflate_loop(_z, {:finished, out}, acc, size, limit) do
    if size + IO.iodata_length(out) == limit, do: IO.iodata_to_binary([acc | out]), else: nil
  end

  defp inflate_loop(_z, _other, _acc, _size, _limit), do: nil

  # The same cap for Brotli, driven through the NIF so output is taken a chunk at
  # a time: `:brotli.decode/1` buffers the whole result before anyone can look.
  defp unbrotli(data, limit) do
    decoder = :brotli_nif.decoder_create()

    unbrotli_loop(
      decoder,
      :brotli_nif.decoder_decompress_stream(decoder, data),
      data,
      [],
      0,
      limit
    )
  catch
    _kind, _reason -> :error
  end

  defp unbrotli_loop(decoder, result, input, acc, size, limit) do
    {acc, size} = take_output(decoder, acc, size, limit)

    cond do
      size > limit ->
        :error

      result == :ok ->
        {:ok, IO.iodata_to_binary(acc)}

      match?({:more_output, _}, result) ->
        {:more_output, left} = result
        input = binary_part(input, byte_size(input) - left, left)

        unbrotli_loop(
          decoder,
          :brotli_nif.decoder_decompress_stream(decoder, input),
          input,
          acc,
          size,
          limit
        )

      true ->
        :error
    end
  end

  defp take_output(_decoder, acc, size, limit) when size > limit, do: {acc, size}

  defp take_output(decoder, acc, size, limit) do
    case :brotli_nif.decoder_take_output(decoder) do
      <<>> -> {acc, size}
      chunk -> take_output(decoder, [acc | chunk], size + byte_size(chunk), limit)
    end
  end

  # ── the two tables ───────────────────────────────────────────────────────

  defp fs_type(<<_version::16, _avg::16, _weight::16, _width::16, fs_type::16, _::binary>>),
    do: {:ok, fs_type}

  defp fs_type(_), do: :error

  defp names(<<_format::16, count::16, strings::16, rest::binary>> = table)
       when byte_size(rest) >= count * 12 do
    records =
      for <<platform::16, encoding::16, language::16, id::16, length::16,
            offset::16 <-
              binary_part(rest, 0, count * 12)>>,
          id in [0, 13, 14],
          rank = rank(platform, encoding, language),
          rank != nil,
          value = decode(platform, slice(table, strings + offset, length)),
          value != nil,
          do: {id, rank, value}

    names =
      records
      |> Enum.group_by(&elem(&1, 0))
      |> Map.new(fn {id, found} -> {id, found |> Enum.min_by(&elem(&1, 1)) |> elem(2)} end)

    {:ok, names}
  end

  defp names(_), do: :error

  # Windows/Unicode first (US English ahead of other languages), Mac Roman last.
  defp rank(3, encoding, 0x0409) when encoding in [1, 10], do: 0
  defp rank(3, encoding, _language) when encoding in [1, 10], do: 1
  defp rank(0, _encoding, _language), do: 2
  defp rank(1, 0, _language), do: 3
  defp rank(_platform, _encoding, _language), do: nil

  defp decode(_platform, nil), do: nil

  defp decode(1, bytes) do
    # Mac Roman agrees with Latin-1 below 0x80, which covers every licence string
    # and URL; above it the character may be wrong but is never a raise.
    bytes |> :unicode.characters_to_binary(:latin1) |> present()
  end

  defp decode(_platform, bytes) do
    case :unicode.characters_to_binary(bytes, {:utf16, :big}) do
      value when is_binary(value) -> present(value)
      _ -> nil
    end
  end

  defp present(value) do
    case String.trim(value) do
      "" -> nil
      trimmed -> trimmed
    end
  end

  # ── the licence ──────────────────────────────────────────────────────────

  defp licence(nil, nil), do: :unstated
  defp licence(text, url), do: from_text(text) || from_url(url) || :not_open

  defp from_text(nil), do: nil

  defp from_text(text) do
    lower = String.downcase(text)

    cond do
      lower =~ "sil open font license" and text =~ "1.1" -> "OFL-1.1"
      lower =~ "apache license" and text =~ "2.0" -> "Apache-2.0"
      true -> nil
    end
  end

  defp from_url(nil), do: nil

  defp from_url(url) do
    case URI.parse(url) do
      %URI{host: host, path: path} when is_binary(host) ->
        from_host(String.downcase(host), path || "")

      _ ->
        nil
    end
  end

  defp from_host(host, _path) when host in ["openfontlicense.org", "www.openfontlicense.org"],
    do: "OFL-1.1"

  defp from_host("scripts.sil.org", path) do
    if String.downcase(path) =~ "ofl", do: "OFL-1.1"
  end

  defp from_host(host, path) when host in ["apache.org", "www.apache.org"] do
    if String.starts_with?(path, "/licenses/LICENSE-2.0"), do: "Apache-2.0"
  end

  defp from_host(_host, _path), do: nil

  # ── bounds ───────────────────────────────────────────────────────────────

  defp slice(bytes, offset, length)
       when offset >= 0 and length >= 0 and offset + length <= byte_size(bytes),
       do: binary_part(bytes, offset, length)

  defp slice(_bytes, _offset, _length), do: nil
end
