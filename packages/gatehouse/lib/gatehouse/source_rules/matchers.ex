defmodule Gatehouse.SourceRules.Matchers do
  @moduledoc """
  The matchers `Gatehouse.SourceRules` builds its rules from: each takes a
  source text and returns the line numbers it matches.
  """
  @moduledoc tier: :internal

  @doc "A matcher: the lines containing any of `strings`."
  def text(strings) do
    strings = List.wrap(strings)

    fn source ->
      re_lines(source, Regex.compile!(Enum.map_join(strings, "|", &Regex.escape/1)))
    end
  end

  @doc "A matcher: the lines each match of `regex` starts on."
  def re(regex), do: &re_lines(&1, regex)

  @doc "A matcher: the lines of the AST nodes `pred` holds for; prose is not code."
  def ast(pred) do
    fn source ->
      case Code.string_to_quoted(source, columns: false) do
        {:ok, quoted} ->
          {_, lines} =
            Macro.prewalk(quoted, [], fn node, acc ->
              if pred.(node), do: {node, [line(node) | acc]}, else: {node, acc}
            end)

          lines |> Enum.reverse()

        {:error, _} ->
          []
      end
    end
  end

  @doc "`matcher` over the code of a source: its leading heredoc and its comment lines blanked."
  def code(matcher), do: fn source -> matcher.(code_of(source)) end

  @doc "`matcher` over the text between `from` and `to` (`nil`: the end), or `[1]` when either is missing."
  def section(from, to, matcher) do
    fn source ->
      case cut(source, from, to) do
        {offset, text} -> Enum.map(matcher.(text), &(&1 + offset))
        nil -> [1]
      end
    end
  end

  @doc "The text between `from` and `to` in `source` with its starting line offset, or `nil`."
  def cut(source, from, to) do
    with [before, rest] <- String.split(source, from, parts: 2),
         [text | _] <- if(to, do: String.split(rest, to, parts: 2), else: [rest, ""]),
         true <- to == nil or String.contains?(rest, to) do
      {length(String.split(before, "\n")) - 1, text}
    else
      _ -> nil
    end
  end

  @doc "`source` with its first heredoc and its comment lines blank, line numbers kept."
  def code_of(source) do
    source
    |> String.split(~s("""), parts: 3)
    |> case do
      [before, doc, rest] -> before <> String.duplicate("\n", count_lines(doc) - 1) <> rest
      _ -> source
    end
    |> String.split("\n")
    |> Enum.map(&if(String.starts_with?(String.trim_leading(&1), "#"), do: "", else: &1))
    |> Enum.join("\n")
  end

  defp count_lines(text), do: length(String.split(text, "\n"))

  defp re_lines(source, regex) do
    for [{at, _}] <- Regex.scan(regex, source, return: :index, capture: :first),
        do: count_lines(binary_part(source, 0, at))
  end

  defp line({_, meta, _}) when is_list(meta), do: meta[:line] || 1
  defp line(_), do: 1
end
