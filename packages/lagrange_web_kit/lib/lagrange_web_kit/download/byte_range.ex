defmodule LagrangeWebKit.Download.ByteRange do
  @moduledoc """
  The one byte range a request asks for (`assets/FR-018`), read from `Range`
  and `If-Range`. Several ranges, another unit, a malformed range or an
  `If-Range` naming other bytes ask for the whole object, as RFC 9110 allows.
  """
  @moduledoc tier: :internal

  @type t :: :full | :unsatisfiable | Range.t()

  @doc "The range of an object of `size` bytes, served under `etag`, that `conn` asks for."
  @spec requested(Plug.Conn.t(), String.t(), non_neg_integer()) :: t()
  def requested(conn, etag, size) do
    with [spec] <- Plug.Conn.get_req_header(conn, "range"),
         true <- if_range_holds?(conn, etag),
         "bytes=" <> set <- String.trim(spec),
         [one] <- String.split(set, ",") do
      parse(String.trim(one), size)
    else
      _ -> :full
    end
  end

  defp if_range_holds?(conn, etag) do
    case Plug.Conn.get_req_header(conn, "if-range") do
      [] -> true
      [value | _] -> String.trim(value) == etag
    end
  end

  defp parse("-" <> suffix, size) do
    case integer(suffix) do
      {:ok, 0} -> :unsatisfiable
      {:ok, _length} when size == 0 -> :unsatisfiable
      {:ok, length} -> max(size - length, 0)..(size - 1)
      :error -> :full
    end
  end

  defp parse(spec, size) do
    case String.split(spec, "-", parts: 2) do
      [first, ""] -> bounded(integer(first), :open, size)
      [first, last] -> bounded(integer(first), integer(last), size)
      _ -> :full
    end
  end

  defp bounded({:ok, first}, :open, size) when first >= size, do: :unsatisfiable
  defp bounded({:ok, first}, :open, size), do: first..(size - 1)
  defp bounded({:ok, first}, {:ok, last}, _size) when last < first, do: :full
  defp bounded({:ok, first}, {:ok, _last}, size) when first >= size, do: :unsatisfiable
  defp bounded({:ok, first}, {:ok, last}, size), do: first..min(last, size - 1)
  defp bounded(_first, _last, _size), do: :full

  defp integer(text) do
    case Integer.parse(text) do
      {value, ""} when value >= 0 -> {:ok, value}
      _ -> :error
    end
  end
end
