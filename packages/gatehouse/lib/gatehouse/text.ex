defmodule Gatehouse.Text do
  @moduledoc """
  no Cyrillic outside the allowlist (`verification/FR-1040`)

  Also `verification/FR-1042` and `verification/FR-1043`. With
  `text: [cyrillic: :forbid]` in `.gatehouse.exs`, every text file git
  lists, tracked or untracked but not ignored, holds no Cyrillic, unless a
  `text: [allow:]` entry, `{glob, reason}`, covers it. An entry with no
  reason, or one that covers no file holding Cyrillic, is a finding.
  `cyrillic: [code: :warn]` warns on the code paths alone and refuses
  nothing; specs, docs, priv text and messages are not judged
  (`verification/FR-1041`). `cyrillic: :allow`, the default, checks nothing.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.{Config, Finding, Glob}

  @rule "cyrillic"
  @ranges [{0x0400, 0x052F}, {0x1C80, 0x1C8F}, {0x2DE0, 0x2DFF}, {0xA640, 0xA69F}]
  @cyrillic Regex.compile!(
              "[" <>
                Enum.map_join(@ranges, fn {lo, hi} ->
                  "\\x{#{Integer.to_string(lo, 16)}}-\\x{#{Integer.to_string(hi, 16)}}"
                end) <> "]",
              "u"
            )
  @sniff 8000
  @code ["lib/**", "test/**", "config/**", "packages/*/lib/**", "packages/*/test/**"]

  # The UTF-8 lead bytes of the checked blocks: the first byte of a 2-byte
  # character, the first two of a 3-byte one (`0xD0` to `0xD4`, `0xE1 0xB2`,
  # `0xE2 0xB7`, `0xEA 0x99`, `0xEA 0x9A`). A file holding none of them
  # holds no Cyrillic and is not split (`testing/FR-1056`).
  @leads (for {lo, hi} <- @ranges, cp <- lo..hi, uniq: true do
            case <<cp::utf8>> do
              <<lead, _>> -> <<lead>>
              <<lead::binary-size(2), _>> -> lead
            end
          end)

  @doc false
  @spec code_globs() :: [String.t()]
  def code_globs, do: @code

  @doc false
  @spec cyrillic_ranges() :: [{non_neg_integer(), non_neg_integer()}]
  def cyrillic_ranges, do: @ranges

  @doc false
  @spec cyrillic?(String.t()) :: boolean()
  def cyrillic?(text), do: Regex.match?(@cyrillic, text)

  @doc false
  @spec cyrillic_byte_pattern() :: String.t()
  def cyrillic_byte_pattern do
    alternation =
      @ranges
      |> Enum.flat_map(fn {lo, hi} -> utf8_sequences(lo, hi) end)
      |> Enum.map_join("|", fn seq -> Enum.map_join(seq, &byte_class/1) end)

    "cyrillic=$(printf '(#{alternation})')\n"
  end

  defp byte_class({byte, byte}), do: octal(byte)
  defp byte_class({lo, hi}), do: "[#{octal(lo)}-#{octal(hi)}]"

  defp octal(byte), do: "\\" <> Integer.to_string(byte, 8)

  defp utf8_sequences(lo, hi) when lo > hi, do: []

  defp utf8_sequences(lo, hi) do
    cond do
      lo < 0x80 and hi >= 0x80 -> utf8_sequences(lo, 0x7F) ++ utf8_sequences(0x80, hi)
      lo < 0x800 and hi >= 0x800 -> utf8_sequences(lo, 0x7FF) ++ utf8_sequences(0x800, hi)
      lo < 0x10000 and hi >= 0x10000 -> utf8_sequences(lo, 0xFFFF) ++ utf8_sequences(0x10000, hi)
      true -> split_continuations(lo, hi)
    end
  end

  defp split_continuations(lo, hi) do
    Enum.find_value(1..3, fn i ->
      mask = Bitwise.bsl(1, 6 * i) - 1

      cond do
        Bitwise.band(lo, Bitwise.bnot(mask)) == Bitwise.band(hi, Bitwise.bnot(mask)) ->
          nil

        Bitwise.band(lo, mask) != 0 ->
          utf8_sequences(lo, Bitwise.bor(lo, mask)) ++
            utf8_sequences(Bitwise.bor(lo, mask) + 1, hi)

        Bitwise.band(hi, mask) != mask ->
          top = Bitwise.band(hi, Bitwise.bnot(mask))
          utf8_sequences(lo, top - 1) ++ utf8_sequences(top, hi)

        true ->
          nil
      end
    end) ||
      [Enum.zip(:binary.bin_to_list(<<lo::utf8>>), :binary.bin_to_list(<<hi::utf8>>))]
  end

  @impl true
  def findings(root) do
    section = Config.section(:text, root)

    case Keyword.get(section, :cyrillic, :allow) do
      :allow -> []
      :forbid -> scan(root, Keyword.get(section, :allow, []))
      scoped when is_list(scoped) -> warn(root, Keyword.get(scoped, :code, :allow))
    end
  end

  defp warn(root, :warn) do
    for {rel, [first | _] = lines} <- held(root, @code),
        do: %{finding(rel, first, stray(length(lines))) | advisory: true}
  end

  defp warn(_root, _setting), do: []

  defp scan(root, entries) do
    {entries, malformed} = Enum.split_with(entries, &valid?/1)
    held = held(root, "**")

    strays =
      for {rel, [first | _] = lines} <- held,
          not Enum.any?(entries, fn {glob, _} -> Glob.match?(glob, rel) end),
          do: finding(rel, first, stray(length(lines)))

    stale =
      for {glob, _reason} <- entries,
          not Enum.any?(held, fn {rel, _} -> Glob.match?(glob, rel) end),
          do: finding(".gatehouse.exs", nil, stale(glob))

    Enum.map(malformed, &finding(".gatehouse.exs", nil, malformed(&1))) ++ strays ++ stale
  end

  defp valid?({glob, reason}) when is_binary(glob) and is_binary(reason),
    do: String.trim(reason) != ""

  defp valid?(_entry), do: false

  defp stray(1), do: "Cyrillic text; write it in English, or move it into translation data"

  defp stray(count),
    do: "Cyrillic text on #{count} lines; write it in English, or move it into translation data"

  defp stale(glob),
    do: "text.allow covers `#{glob}`, which holds no Cyrillic now; a person drops the entry"

  defp malformed(entry),
    do: "text.allow entry #{inspect(entry)} is not {glob, reason} with a reason"

  defp finding(file, line, message),
    do: %Finding{rule: @rule, file: file, line: line, message: message}

  # The 1-based numbers of the lines of the file at `rel` holding Cyrillic;
  # `[]` for a binary file and for one without a lead byte of `@leads`.
  @spec cyrillic_lines(Path.t(), Path.t()) :: [pos_integer()]
  defp cyrillic_lines(root, rel) do
    with {:ok, text} <- Gatehouse.SourceCache.read(Path.join(root, rel)),
         {_at, _size} <- :binary.match(text, @leads),
         true <- text?(text) do
      text
      |> String.split("\n")
      |> Enum.with_index(1)
      |> Enum.flat_map(fn {line, n} -> if cyrillic?(line), do: [n], else: [] end)
    else
      _ -> []
    end
  end

  defp text?(text) do
    String.valid?(text) and
      not String.contains?(binary_part(text, 0, min(byte_size(text), @sniff)), <<0>>)
  end

  defp held(root, globs) do
    for rel <- Gatehouse.SourceRules.listed(root, globs, excluded: true),
        lines = cyrillic_lines(root, rel),
        lines != [],
        do: {rel, lines}
  end
end
