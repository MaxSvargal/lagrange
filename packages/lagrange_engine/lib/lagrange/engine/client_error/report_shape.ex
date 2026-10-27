defmodule Lagrange.Engine.ClientError.ReportShape do
  @moduledoc """
  What a browser error report becomes before it is stored: its bounds, its
  fingerprint and its window.

  Pure, so the grouping rule can be held by a property over messages rather
  than by examples: two reports that differ only in the numbers in them are
  one error, and two that differ in words are two.
  """
  @moduledoc tier: :internal

  # Bytes, not characters: the bound is on what is stored.
  @bounds %{message: 2_048, stack: 16_384, page_url: 2_048, user_agent: 512}

  # Ten minutes: a looping error is one row per page per window.
  @window_seconds 600

  @doc "The byte bound of each bounded field."
  @spec bounds() :: %{atom() => pos_integer()}
  def bounds, do: @bounds

  @doc "The length of one window, in seconds."
  @spec window_seconds() :: pos_integer()
  def window_seconds, do: @window_seconds

  @doc """
  `value` cut to at most `limit` bytes, on a character boundary, and whether
  it was cut. `nil` stays `nil`.
  """
  @spec bound(String.t() | nil, pos_integer()) :: {String.t() | nil, boolean()}
  def bound(nil, _limit), do: {nil, false}
  def bound(value, limit) when byte_size(value) <= limit, do: {value, false}
  def bound(value, limit), do: {whole_characters(binary_part(value, 0, limit)), true}

  # A cut can land inside a multi-byte character; drop the partial one.
  defp whole_characters(prefix) do
    if String.valid?(prefix),
      do: prefix,
      else: whole_characters(binary_part(prefix, 0, byte_size(prefix) - 1))
  end

  @doc """
  The group a report belongs to: `sha256(source <> message_head <> top_frame)`,
  hex encoded.
  """
  @spec fingerprint(atom(), String.t(), String.t() | nil) :: String.t()
  def fingerprint(source, message, stack) do
    Lagrange.Engine.Digest.bytes([
      Atom.to_string(source),
      0,
      message_head(message),
      0,
      top_frame(stack)
    ])
  end

  @doc """
  The message with its numbers and hex runs replaced by `#`, so an id, a
  count or an address in a message does not split a group.

  A hex run counts only when it holds a digit: `facade` is a word.
  """
  @spec message_head(String.t()) :: String.t()
  def message_head(message) do
    message
    |> String.replace(~r/0x[0-9a-f]+/i, "#")
    |> String.replace(~r/\b(?=[0-9a-f-]*\d)[0-9a-f-]{6,}\b/i, "#")
    |> String.replace(~r/\d+/, "#")
  end

  @doc """
  The first stack line that names a frame (`at …` in Chromium and WebKit,
  `fn@url` in Firefox), with its column stripped, so the same throw from
  the same line is one group whatever the minifier did to the column.
  """
  @spec top_frame(String.t() | nil) :: String.t()
  def top_frame(nil), do: ""

  def top_frame(stack) do
    stack
    |> String.split("\n")
    |> Enum.map(&String.trim/1)
    |> Enum.find("", &frame?/1)
    |> String.replace(~r/:\d+(\)?)$/, "\\1")
  end

  defp frame?(line), do: String.starts_with?(line, "at ") or String.contains?(line, "@")

  @doc "The start of the window `at` falls in."
  @spec window_start(DateTime.t()) :: DateTime.t()
  def window_start(at) do
    seconds = DateTime.to_unix(at)
    DateTime.from_unix!(seconds - rem(seconds, @window_seconds), :second) |> with_usec()
  end

  defp with_usec(at), do: %{at | microsecond: {0, 6}}
end
