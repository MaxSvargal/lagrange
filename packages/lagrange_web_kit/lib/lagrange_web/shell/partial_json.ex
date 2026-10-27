defmodule LagrangeWeb.Shell.PartialJson do
  @moduledoc """
  A prefix of a JSON document, repaired into a document.

  Replies are JSON and unreadable to `Jason.decode/1` until their last byte;
  this makes a half-arrived reply decodable, holding the parts that arrived.

  ## Why this repairs and delegates rather than parsing

  ⚠️ This module only knows where brackets balance and strings begin and end:
  it decides where to cut and what to append, and `Jason` stays the single
  authority on JSON, so a field never draws differently once settled.

  ## A partial string is kept; a partial anything-else is cut

    * A trailing **value** string is kept and closed: it is genuinely the
      start of the finished sentence.
    * A trailing **key** string, number, literal, lone `:` or lone `,` is cut
      back to the last settled point. `12` is not a prefix of `125`, and a key
      with no value is a field that has not arrived.

  ⚠️ Both outcomes are monotone in the prefix, but the transcript still guards
  on that, since `Jason` refusing a repair would otherwise unshow a field.
  """
  @moduledoc tier: :internal

  @doc """
  Repairs a prefix of a JSON document into one `Jason.decode/1` can read.

  Returns `:error` when nothing readable can be recovered -- which is the
  normal answer for the first handful of bytes of a reply.
  """
  @spec complete(term()) :: {:ok, binary()} | :error
  def complete(text) when is_binary(text) do
    repaired =
      text
      |> String.trim_leading()
      |> do_strip_fence()
      |> repair()

    if repaired == "" or not String.valid?(repaired) do
      :error
    else
      {:ok, repaired}
    end
  end

  def complete(_other), do: :error

  @doc """
  Drops a leading code fence, tolerating one that has not closed yet.

  Public because the *settled* reply needs the same rule under a stricter
  decode: a reply that arrived whole and fenced must read as the reply, not as
  a code block of its own transport, and it must not be
  routed through `complete/1` -- a settled reply that genuinely failed to parse
  has to stay diagnosable rather than be salvaged into a partial view.
  """
  @spec strip_fence(binary()) :: binary()
  def strip_fence(text) when is_binary(text), do: do_strip_fence(text)

  # ⚠️ A copy of `Lagrange.Engine.Roles.Reply.strip_fence/1`'s rule, not a call:
  # that one is all-or-nothing by contract, this one is best-effort cosmetics.
  #
  # Mid-stream an unterminated fence is the normal case, so the copy diverges;
  # the two agree on what counts as a fence.
  defp do_strip_fence("```" <> rest) do
    case String.split(rest, "\n", parts: 2) do
      [_language, body] -> strip_trailing_fence(body)
      [only] -> only
    end
  end

  defp do_strip_fence(text), do: text

  defp strip_trailing_fence(body) do
    trimmed = String.trim_trailing(body)

    if String.ends_with?(trimmed, "```") do
      binary_part(trimmed, 0, byte_size(trimmed) - 3)
    else
      body
    end
  end

  # One pass, no backtracking, so it cannot loop. The state is a stack of open
  # containers, the byte offset of the last settled point together with the
  # stack as it stood there, and what the scan is in the middle of.
  defp repair(text), do: finish(text, scan(text, 0, [], {0, []}, :out))

  defp scan(<<>>, _i, stack, safe, mode), do: {stack, safe, mode}

  # --- inside a string -------------------------------------------------------

  defp scan(<<?\\, rest::binary>>, i, stack, safe, {:string, kind}),
    do: scan(rest, i + 1, stack, safe, {:escape, kind, i})

  # A value string closes a member: everything up to here is settled.
  defp scan(<<?", rest::binary>>, i, stack, _safe, {:string, :value}),
    do: scan(rest, i + 1, stack, {i + 1, stack}, :out)

  # A key closes nothing. The member is settled by its value, not its name.
  defp scan(<<?", rest::binary>>, i, stack, safe, {:string, :key}),
    do: scan(rest, i + 1, stack, safe, :out)

  # ⚠️ Byte-wise, and safe to be: every continuation byte of a multi-byte
  # codepoint is >= 0x80, so none of them can be mistaken for `"` or `\`.
  defp scan(<<_c, rest::binary>>, i, stack, safe, {:string, _kind} = mode),
    do: scan(rest, i + 1, stack, safe, mode)

  defp scan(<<?u, rest::binary>>, i, stack, safe, {:escape, kind, start}),
    do: scan(rest, i + 1, stack, safe, {:unicode, kind, start, 4})

  defp scan(<<_c, rest::binary>>, i, stack, safe, {:escape, kind, _start}),
    do: scan(rest, i + 1, stack, safe, {:string, kind})

  defp scan(<<_c, rest::binary>>, i, stack, safe, {:unicode, kind, _start, 1}),
    do: scan(rest, i + 1, stack, safe, {:string, kind})

  defp scan(<<_c, rest::binary>>, i, stack, safe, {:unicode, kind, start, n}),
    do: scan(rest, i + 1, stack, safe, {:unicode, kind, start, n - 1})

  # --- a bare token: a number, `true`, `false`, `null` -----------------------

  # It ends where a delimiter begins, and only then is it settled. The
  # delimiter itself is handed back to `:out` unconsumed, which terminates
  # because the mode has changed.
  defp scan(<<c, _rest::binary>> = bin, i, stack, _safe, :bare)
       when c in ~c|,}]| or c in ~c| \t\n\r| do
    scan(bin, i, stack, {i, stack}, :out)
  end

  defp scan(<<_c, rest::binary>>, i, stack, safe, :bare),
    do: scan(rest, i + 1, stack, safe, :bare)

  # --- structure -------------------------------------------------------------

  defp scan(<<?{, rest::binary>>, i, stack, _safe, :out) do
    opened = [{:object, :key} | stack]
    scan(rest, i + 1, opened, {i + 1, opened}, :out)
  end

  defp scan(<<?[, rest::binary>>, i, stack, _safe, :out) do
    opened = [:array | stack]
    scan(rest, i + 1, opened, {i + 1, opened}, :out)
  end

  defp scan(<<c, rest::binary>>, i, [_frame | stack], _safe, :out) when c in ~c|}]|,
    do: scan(rest, i + 1, stack, {i + 1, stack}, :out)

  # A closer with nothing open is malformed; ignoring it leaves `safe` where it
  # was, so the repair falls back to the last thing that did parse.
  defp scan(<<c, rest::binary>>, i, [], safe, :out) when c in ~c|}]|,
    do: scan(rest, i + 1, [], safe, :out)

  defp scan(<<?:, rest::binary>>, i, [{:object, _kind} | stack], safe, :out),
    do: scan(rest, i + 1, [{:object, :value} | stack], safe, :out)

  defp scan(<<?,, rest::binary>>, i, [{:object, _kind} | stack], safe, :out),
    do: scan(rest, i + 1, [{:object, :key} | stack], safe, :out)

  defp scan(<<?", rest::binary>>, i, stack, safe, :out),
    do: scan(rest, i + 1, stack, safe, {:string, string_kind(stack)})

  defp scan(<<c, rest::binary>>, i, stack, safe, :out) when c in ~c|, \t\n\r|,
    do: scan(rest, i + 1, stack, safe, :out)

  defp scan(<<_c, rest::binary>>, i, stack, safe, :out),
    do: scan(rest, i + 1, stack, safe, :bare)

  # The one bit of state that tells a key from a value, flipped by `:` and `,`.
  defp string_kind([{:object, :key} | _rest]), do: :key
  defp string_kind(_array_or_value), do: :value

  defp finish(text, {stack, _safe, {:string, :value}}),
    do: keep(text, byte_size(text), stack)

  defp finish(text, {stack, _safe, {:escape, :value, start}}), do: keep(text, start, stack)

  defp finish(text, {stack, _safe, {:unicode, :value, start, _n}}), do: keep(text, start, stack)

  defp finish(text, {_stack, {offset, safe_stack}, _cut}),
    do: binary_part(text, 0, offset) <> closers(safe_stack)

  # ⚠️ `whole_codepoints/1` guards a mid-codepoint cut today's producer never
  # makes but a buffer-slicing one would; a half-written emoji must not crash.
  defp keep(text, length, stack) do
    whole_codepoints(binary_part(text, 0, length)) <> "\"" <> closers(stack)
  end

  defp whole_codepoints(""), do: ""

  defp whole_codepoints(binary) do
    if String.valid?(binary) do
      binary
    else
      whole_codepoints(binary_part(binary, 0, byte_size(binary) - 1))
    end
  end

  defp closers(stack) do
    Enum.map_join(stack, "", fn
      {:object, _kind} -> "}"
      :array -> "]"
    end)
  end
end
