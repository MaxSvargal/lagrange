defmodule AxonnFonts.FontFaces do
  @moduledoc """
  The `@font-face` rules in one piece of CSS, with every source made absolute.

  Pure: CSS text and the URL it resolves against in, faces out. The base is the
  sheet's own final address for a linked sheet (`Capture`'s `style_sources`) and
  the page's base for an inline `<style>` (`Capture`'s `base`) -- a sheet at
  `/css/site.css` saying `url(../fonts/x.woff)` means `/fonts/x.woff`.

  Each face is `%{family, weight, style, sources: [%{url, format}]}`, in the
  sheet's order, and each face's sources in the `src` list's order, so the
  first source in a readable format is the one picked, the way a browser
  would.

  What is dropped, and why:

    * `local()` -- names a font on the visitor's machine. There is nothing to
      fetch, and a local name is not a file whose licence can be read.
    * `data:` -- the bytes are already in the sheet; a face carried that way is
      not self-hosted, and licence bounds are checked against fetched sizes.
    * anything that does not resolve to an `http`/`https` URL.
    * a rule with no `font-family`, or with no source left after the above.

  `format()` keeps its first hint, lowercased and with a `-variations` suffix
  dropped (`woff2-variations` is still WOFF2 to `FontLicence`), or `nil` when
  the entry gave none. `tech()` is read past and not kept: it names what the
  font needs from the renderer, which says nothing about whether its licence
  can be read.

  `font-weight` keeps its value as written, with `normal` as `"400"` and `bold`
  as `"700"`; a variable range such as `100 900` stays a range. `font-style`
  is `"normal"` or `"italic"`, with `oblique` read as italic. Both default the
  way CSS defaults them.
  """
  @moduledoc tier: :internal

  @type source :: %{url: String.t(), format: String.t() | nil}
  @type face :: %{
          family: String.t(),
          weight: String.t(),
          style: String.t(),
          sources: [source()]
        }

  @doc """
  Every usable `@font-face` rule in `css`, with sources resolved against `base`.
  """
  @spec read(String.t(), String.t()) :: [face()]
  def read(css, base) when is_binary(css) and is_binary(base) do
    ~r/@font-face\s*\{([^}]*)\}/i
    |> Regex.scan(strip_comments(css), capture: :all_but_first)
    |> Enum.flat_map(fn [body] -> face(declarations(body), base) end)
  end

  def read(_css, _base), do: []

  defp strip_comments(css), do: Regex.replace(~r|/\*.*?\*/|s, css, "")

  defp declarations(body) do
    body
    |> split_top(?;)
    |> Enum.flat_map(fn declaration ->
      case String.split(declaration, ":", parts: 2) do
        [name, value] -> [{name |> String.trim() |> String.downcase(), String.trim(value)}]
        _other -> []
      end
    end)
    |> Map.new()
  end

  defp face(declarations, base) do
    with family when is_binary(family) and family != "" <- family(declarations["font-family"]),
         [_ | _] = sources <- sources(declarations["src"], base) do
      [
        %{
          family: family,
          weight: weight(declarations["font-weight"]),
          style: style(declarations["font-style"]),
          sources: sources
        }
      ]
    else
      _unusable -> []
    end
  end

  defp family(nil), do: nil

  defp family(value) do
    value
    |> unquote_value()
    |> String.split()
    |> Enum.join(" ")
  end

  defp weight(nil), do: "400"

  defp weight(value) do
    case value |> String.downcase() |> String.split() do
      ["normal"] -> "400"
      ["bold"] -> "700"
      [] -> "400"
      parts -> Enum.join(parts, " ")
    end
  end

  defp style(nil), do: "normal"

  defp style(value) do
    case value |> String.downcase() |> String.split() do
      ["italic" | _rest] -> "italic"
      ["oblique" | _rest] -> "italic"
      _other -> "normal"
    end
  end

  defp sources(nil, _base), do: []

  defp sources(value, base) do
    value
    |> split_top(?,)
    |> Enum.flat_map(&source(&1, base))
  end

  # One entry of a `src` list: `url(<u>) format(<f>)? tech(<t>)?`, or
  # `local(<name>)`.
  @entry ~r/^\s*(url|local)\(\s*(?:"([^"]*)"|'([^']*)'|([^)]*?))\s*\)(.*)$/is

  defp source(entry, base) do
    case Regex.run(@entry, entry) do
      [_all, kind, double, single, bare, hints] ->
        case String.downcase(kind) do
          "local" -> []
          "url" -> located(Enum.find([double, single, bare], "", &(&1 != "")), hints, base)
        end

      nil ->
        []
    end
  end

  defp located(url, hints, base) do
    url = String.trim(url)

    with false <- url == "" or String.starts_with?(String.downcase(url), "data:"),
         {:ok, absolute} <- absolute(base, url) do
      [%{url: absolute, format: format(hints)}]
    else
      _dropped -> []
    end
  end

  defp absolute(base, url) do
    case URI.merge(base, url) do
      %URI{scheme: scheme, host: host} = uri
      when scheme in ["http", "https"] and is_binary(host) and host != "" ->
        {:ok, URI.to_string(uri)}

      _other ->
        :error
    end
  rescue
    ArgumentError -> :error
  end

  defp format(hints) do
    case Regex.run(~r/format\(\s*([^)]*)\)/i, hints, capture: :all_but_first) do
      [list] ->
        case list |> split_top(?,) |> Enum.map(&unquote_value/1) |> Enum.reject(&(&1 == "")) do
          [first | _rest] ->
            first |> String.downcase() |> String.replace_suffix("-variations", "")

          [] ->
            nil
        end

      nil ->
        nil
    end
  end

  defp unquote_value(value) do
    value
    |> String.trim()
    |> String.trim(~s("))
    |> String.trim("'")
    |> String.trim()
  end

  # Splits on `separator` where it is outside quotes and parentheses, so a
  # `;` inside `url("a;b.woff")` or a `,` inside `format("woff2", "woff")`
  # does not cut an entry in two.
  defp split_top(text, separator) do
    {parts, current, _depth, _quote} =
      for <<char::utf8 <- text>>, reduce: {[], [], 0, nil} do
        {parts, current, depth, nil} when char in [?", ?'] ->
          {parts, [char | current], depth, char}

        {parts, current, depth, quote} when char == quote ->
          {parts, [char | current], depth, nil}

        {parts, current, depth, nil} when char == ?( ->
          {parts, [char | current], depth + 1, nil}

        {parts, current, depth, nil} when char == ?) ->
          {parts, [char | current], max(depth - 1, 0), nil}

        {parts, current, 0, nil} when char == separator ->
          {[finish(current) | parts], [], 0, nil}

        {parts, current, depth, quote} ->
          {parts, [char | current], depth, quote}
      end

    [finish(current) | parts]
    |> Enum.reverse()
    |> Enum.reject(&(&1 == ""))
  end

  defp finish(reversed), do: reversed |> Enum.reverse() |> List.to_string() |> String.trim()
end
