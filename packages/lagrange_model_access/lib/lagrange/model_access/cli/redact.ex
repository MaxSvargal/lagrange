defmodule Lagrange.ModelAccess.Cli.Redact do
  @moduledoc """
  What a failure tail may carry out of the child: the credentials this
  invocation handed it, replaced by value; a character the byte bound
  split, dropped; anything else unrepresentable, replaced by U+FFFD.

  Pure functions over bytes. `Lagrange.ModelAccess.Cli.Stream` calls them
  once the stream has ended, and on each raw line it captures.
  """
  @moduledoc tier: :internal

  # Exactly `@min_redactable_bytes` long, so redaction never lengthens the tail.
  @redaction "[REDACTED]"

  # The shortest env value redacted, in bytes. A guard against short values
  # like "en_US" carpeting the tail, far below any credential. Never below
  # `byte_size(@redaction)`.
  @min_redactable_bytes 10

  # The values this invocation handed the child, matched exactly, never by
  # pattern (a regex fails open on an unforeseen format). Names are kept: they
  # say which credential was rejected. Longest first, so a value containing
  # another is replaced whole.
  @doc false
  def redactable_secrets(env) when is_list(env) do
    env
    |> Enum.flat_map(fn
      {_name, value} when is_binary(value) -> [value]
      _entry -> []
    end)
    |> Enum.filter(&(byte_size(&1) >= @min_redactable_bytes))
    |> Enum.uniq()
    |> Enum.sort_by(&byte_size/1, :desc)
  end

  def redactable_secrets(_env), do: []

  # Untrusted input bound for a `jsonb` payload, so invalid UTF-8 degrades
  # rather than failing the event. Redaction runs first, on raw bytes that
  # still match the env values, and only once the stream has ended, since a
  # chunk can split a credential.
  @doc false
  def printable_tail(tail, secrets) do
    tail
    |> redact(secrets)
    |> drop_split_lead()
    |> scrub()
  rescue
    # Never the unredacted `tail`.
    _error -> ""
  end

  @doc false
  def redact(tail, []), do: tail

  def redact(tail, secrets) do
    tail
    |> replace_whole(secrets)
    |> redact_head(secrets)
    |> redact_foot(secrets)
  end

  defp replace_whole(tail, secrets) do
    Enum.reduce(secrets, tail, &:binary.replace(&2, &1, @redaction, [:global]))
  end

  # A partial secret is still a secret: a credential straddling the tail's cut
  # leaves its back half at offset 0.
  defp redact_head(tail, secrets) do
    case Enum.find_value(secrets, &head_fragment(tail, &1)) do
      nil -> tail
      length -> @redaction <> binary_part(tail, length, byte_size(tail) - length)
    end
  end

  # The mirror case: a child killed mid-write leaves a front half at the end.
  defp redact_foot(tail, secrets) do
    case Enum.find_value(secrets, &foot_fragment(tail, &1)) do
      nil -> tail
      length -> binary_part(tail, 0, byte_size(tail) - length) <> @redaction
    end
  end

  defp head_fragment(tail, secret) do
    Enum.find(fragment_lengths(tail, secret), fn length ->
      String.starts_with?(tail, binary_part(secret, byte_size(secret) - length, length))
    end)
  end

  defp foot_fragment(tail, secret) do
    Enum.find(fragment_lengths(tail, secret), fn length ->
      String.ends_with?(tail, binary_part(secret, 0, length))
    end)
  end

  # Longest first, strictly shorter than the value and never longer than the
  # tail. Fragments below `@min_redactable_bytes` are a known residual.
  defp fragment_lengths(tail, secret) do
    longest = min(byte_size(secret) - 1, byte_size(tail))

    if longest < @min_redactable_bytes,
      do: [],
      else: longest..@min_redactable_bytes//-1
  end

  # The tail is cut from the end of the stream, so only its front can hold
  # continuation bytes (`10xxxxxx`) whose lead byte was cut away.
  defp drop_split_lead(<<byte, rest::binary>>) when byte >= 0b1000_0000 and byte <= 0b1011_1111,
    do: drop_split_lead(rest)

  defp drop_split_lead(tail), do: tail

  # A valid tail, the common case, is returned untouched.
  defp scrub(tail) do
    if String.valid?(tail), do: tail, else: scrub(tail, "")
  end

  defp scrub(<<>>, kept), do: kept

  # `::utf8` refuses overlong encodings and lone surrogates, so what survives
  # is what `Jason` can encode.
  defp scrub(<<codepoint::utf8, rest::binary>>, kept),
    do: scrub(rest, kept <> <<codepoint::utf8>>)

  defp scrub(<<_byte, rest::binary>>, kept), do: scrub(rest, kept <> "�")
end
