defmodule LagrangeFonts.FontLicence.Bounded do
  @moduledoc false
  # The decompression `LagrangeFonts.FontLicence` reads a WOFF or WOFF2 table
  # through, each capped at the length the table's directory declared.

  # Inflates to at most `limit` bytes. A stream that wants more is not the table
  # its directory declared, and a caller that trusted the declaration would be
  # the one a small file exhausts.
  @doc false
  @spec inflate(binary(), non_neg_integer()) :: binary() | nil
  def inflate(data, limit) do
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
  @doc false
  @spec unbrotli(binary(), non_neg_integer()) :: {:ok, binary()} | :error
  def unbrotli(data, limit) do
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
end
