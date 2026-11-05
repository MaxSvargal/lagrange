defmodule Gatehouse.Text do
  @moduledoc """
  no Cyrillic outside the allowlist (`verification/FR-1040`)

  Also `verification/FR-1042` and `verification/FR-1043`. With
  `text: [cyrillic: :forbid]` in `.gatehouse.exs`, every text file git
  lists, tracked or untracked but not ignored, holds no Cyrillic, unless a
  `text: [allow:]` entry, `{glob, reason}`, covers it. An entry with no
  reason, or one that covers no file holding Cyrillic, is a finding.
  `cyrillic: :allow`, the default, checks nothing.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.{Config, Finding, Glob}

  @rule "cyrillic"
  @cyrillic ~r/[\x{0400}-\x{052F}\x{1C80}-\x{1C8F}\x{2DE0}-\x{2DFF}\x{A640}-\x{A69F}]/u
  @sniff 8000

  @impl true
  def findings(root) do
    section = Config.section(:text, root)

    case Keyword.get(section, :cyrillic, :allow) do
      :allow -> []
      :forbid -> scan(root, Keyword.get(section, :allow, []))
    end
  end

  defp scan(root, entries) do
    {entries, malformed} = Enum.split_with(entries, &valid?/1)

    held =
      for rel <- files(root), lines = cyrillic_lines(root, rel), lines != [], do: {rel, lines}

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
  # `[]` for a binary file.
  @spec cyrillic_lines(Path.t(), Path.t()) :: [pos_integer()]
  defp cyrillic_lines(root, rel) do
    with {:ok, text} <- File.read(Path.join(root, rel)),
         true <- text?(text) do
      text
      |> String.split("\n")
      |> Enum.with_index(1)
      |> Enum.flat_map(fn {line, n} -> if Regex.match?(@cyrillic, line), do: [n], else: [] end)
    else
      _ -> []
    end
  end

  defp text?(text) do
    String.valid?(text) and
      not String.contains?(binary_part(text, 0, min(byte_size(text), @sniff)), <<0>>)
  end

  # Tracked and untracked, not ignored; outside a checkout, a walk that
  # follows no symlink.
  defp files(root), do: Gatehouse.SourceRules.listed(root, "**", excluded: true)
end
