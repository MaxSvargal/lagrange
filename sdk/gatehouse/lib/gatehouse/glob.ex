defmodule Gatehouse.Glob do
  @moduledoc """
  Path globs as anchored regexes: `**/` is any number of directories, a
  trailing `/**` anything below, `*` any name part, `?` one character and
  `{a,b}` either. A `Regex` passes through.
  """

  @doc "The anchored regex matching what `globs` (one or a list, globs or regexes) match."
  @spec to_regex(String.t() | Regex.t() | [String.t() | Regex.t()]) :: Regex.t()
  def to_regex(%Regex{} = regex), do: regex
  def to_regex(glob) when is_binary(glob), do: to_regex([glob])

  def to_regex(globs) when is_list(globs) do
    case Enum.map(globs, &source/1) do
      [] -> ~r/(?!)/
      sources -> Regex.compile!("^(?:" <> Enum.join(sources, "|") <> ")$")
    end
  end

  @doc "Whether `path` matches `globs`."
  def match?(globs, path), do: Regex.match?(to_regex(globs), path)

  defp source(%Regex{source: source}), do: "(?:" <> source <> ")"
  defp source(glob) when is_binary(glob), do: translate(glob, "", 0)

  defp translate("", out, 0), do: out
  defp translate("", _out, _depth), do: raise(ArgumentError, "unclosed { in glob")
  defp translate("**/" <> rest, out, depth), do: translate(rest, out <> "(?:.*/)?", depth)
  defp translate("/**", out, depth), do: translate("", out <> "/.*", depth)
  defp translate("**" <> rest, out, depth), do: translate(rest, out <> ".*", depth)
  defp translate("*" <> rest, out, depth), do: translate(rest, out <> "[^/]*", depth)
  defp translate("?" <> rest, out, depth), do: translate(rest, out <> "[^/]", depth)
  defp translate("{" <> rest, out, depth), do: translate(rest, out <> "(?:", depth + 1)

  defp translate("}" <> rest, out, depth) when depth > 0,
    do: translate(rest, out <> ")", depth - 1)

  defp translate("," <> rest, out, depth) when depth > 0, do: translate(rest, out <> "|", depth)

  defp translate(<<char::utf8, rest::binary>>, out, depth),
    do: translate(rest, out <> Regex.escape(<<char::utf8>>), depth)
end
