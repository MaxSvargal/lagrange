defmodule AxonnCanvas.Fold.Scanner do
  @moduledoc """
  Counts a design's elements the way the frame stamps them, and marks each one.

  The frame builds its document with `parse5`'s **tokenizer** and no tree
  builder (`assets/js/inspector/stack.js`), and `identity.js` stamps each
  element `"<variantId>:<n>"` as `stack.js` creates it. So the n-th identity is
  the n-th start tag in source order, not the n-th element of a spec-built tree.
  This walks the source with the same rules and nothing more:

  - comments (`<!--`, including the abrupt `<!-->` and `<!--->`), bogus comments
    (`<!…>`, `<?…>`, `</` followed by a non-letter) and `<!DOCTYPE>` are passed
    over;
  - end tags are parsed, attributes and quotes included, and emit nothing;
  - a start tag is parsed with its attributes' quoting rules, and one cut off by
    the end of the document is not emitted, as `parse5` does not emit it;
  - `html`, `head` and `body` are not counted, and do not switch the tokenizer;
  - after `style`, `script`, `xmp`, `iframe`, `noembed`, `noframes` (RAWTEXT)
    and `title`, `textarea` (RCDATA), nothing is a tag until that element's own
    end tag, unless the start tag was self-closing;
  - a start tag already carrying `data-axonn-element` keeps that identity and
    does not advance the count (`identity.js` `stamp`).

  Each counted start tag gains `data-axonn-fold="#<n>"` directly after its name.
  Everything else in the source is left byte for byte.
  """
  @moduledoc tier: :internal

  @marker "data-axonn-fold"
  @skip ~w(html head body)
  @void ~w(area base br col embed hr img input link meta param source track wbr)
  @raw ~w(style script xmp iframe noembed noframes title textarea)
  @whitespace [?\s, ?\t, ?\n, ?\r, ?\f]

  @typedoc "One counted start tag: its name, the byte offset just after the name, its key."
  @type start :: %{name: String.t(), offset: non_neg_integer(), key: String.t()}

  @doc "The attribute each counted element is marked with."
  @spec marker() :: String.t()
  def marker, do: @marker

  @doc "`html` with every counted start tag marked."
  @spec mark(String.t()) :: String.t()
  def mark(html) when is_binary(html) do
    {parts, last} =
      html
      |> starts()
      |> Enum.map_reduce(0, fn %{offset: offset, key: key}, from ->
        part = [
          binary_part(html, from, offset - from),
          " ",
          @marker,
          "=\"",
          key,
          "\""
        ]

        {part, offset}
      end)

    IO.iodata_to_binary([parts, binary_part(html, last, byte_size(html) - last)])
  end

  @doc """
  The counted start tags of `html`, in the order the frame stamps them. Elements
  that keep an identity they already carried are left out, as they take no
  number.
  """
  @spec starts(String.t()) :: [start()]
  def starts(html) when is_binary(html) do
    html |> data(0, 0, []) |> Enum.reverse()
  end

  # ── DATA ────────────────────────────────────────────────────────────────────

  defp data(html, pos, count, acc) do
    case :binary.match(html, "<", scope: {pos, byte_size(html) - pos}) do
      :nomatch -> acc
      {at, 1} -> open(html, at, count, acc)
    end
  end

  defp open(html, at, count, acc) do
    case rest(html, at + 1) do
      "!--" <> _ -> comment(html, at + 4, count, acc)
      "!" <> _ -> until_gt(html, at + 2, count, acc)
      "?" <> _ -> until_gt(html, at + 1, count, acc)
      "/>" <> _ -> data(html, at + 3, count, acc)
      <<"/", c, _::binary>> when c in ?a..?z or c in ?A..?Z -> end_tag(html, at + 2, count, acc)
      "/" -> acc
      "/" <> _ -> until_gt(html, at + 2, count, acc)
      <<c, _::binary>> when c in ?a..?z or c in ?A..?Z -> start_tag(html, at + 1, count, acc)
      _text -> data(html, at + 1, count, acc)
    end
  end

  defp comment(html, pos, count, acc) do
    case rest(html, pos) do
      ">" <> _ ->
        data(html, pos + 1, count, acc)

      "->" <> _ ->
        data(html, pos + 2, count, acc)

      _body ->
        case :binary.match(html, ["-->", "--!>"], scope: {pos, byte_size(html) - pos}) do
          :nomatch -> acc
          {at, len} -> data(html, at + len, count, acc)
        end
    end
  end

  defp until_gt(html, pos, count, acc) do
    case :binary.match(html, ">", scope: {pos, byte_size(html) - pos}) do
      :nomatch -> acc
      {at, 1} -> data(html, at + 1, count, acc)
    end
  end

  defp end_tag(html, pos, count, acc) do
    {_name, after_name} = name(html, pos)

    case attributes(html, after_name) do
      :eof -> acc
      {:done, next, _self_closing, _attrs} -> data(html, next, count, acc)
    end
  end

  defp start_tag(html, pos, count, acc) do
    {name, after_name} = name(html, pos)

    case attributes(html, after_name) do
      :eof ->
        acc

      {:done, next, _self_closing, _attrs} when name in @skip ->
        data(html, next, count, acc)

      {:done, next, self_closing, attrs} ->
        {count, acc} =
          if "data-axonn-element" in attrs,
            do: {count, acc},
            else:
              {count + 1,
               [%{name: name, offset: after_name, key: "#" <> Integer.to_string(count)} | acc]}

        if name in @raw and name not in @void and not self_closing,
          do: raw(html, next, name, count, acc),
          else: data(html, next, count, acc)
    end
  end

  # ── RAWTEXT / RCDATA: only this element's own end tag ends it ──────────────

  defp raw(html, pos, name, count, acc) do
    case :binary.match(html, "</", scope: {pos, byte_size(html) - pos}) do
      :nomatch ->
        acc

      {at, 2} ->
        if appropriate_end?(html, at + 2, name),
          do: data(html, at, count, acc),
          else: raw(html, at + 2, name, count, acc)
    end
  end

  defp appropriate_end?(html, pos, name) do
    size = byte_size(name)

    case rest(html, pos) do
      <<candidate::binary-size(^size), c, _::binary>> ->
        String.downcase(candidate, :ascii) == name and (c in @whitespace or c in [?/, ?>])

      _short ->
        false
    end
  end

  # ── tag name and attributes, `parse5`'s states ─────────────────────────────

  defp name(html, pos) do
    stop = scan_until(html, pos, fn c -> c in @whitespace or c in [?/, ?>] end)
    {html |> binary_part(pos, stop - pos) |> String.downcase(:ascii), stop}
  end

  # Returns `{:done, position after '>', self_closing?, attribute names}` or
  # `:eof` when the tag never closes.
  defp attributes(html, pos), do: before_name(html, pos, [])

  defp before_name(html, pos, names) do
    case rest(html, pos) do
      "" -> :eof
      <<c, _::binary>> when c in @whitespace -> before_name(html, pos + 1, names)
      "/" <> _ -> self_closing(html, pos + 1, names)
      ">" <> _ -> {:done, pos + 1, false, names}
      _name -> attribute_name(html, pos, names)
    end
  end

  defp attribute_name(html, pos, names) do
    # The first character is taken whatever it is -- `=` included -- and the
    # name runs to whitespace, `/`, `>` or `=`.
    stop = scan_until(html, pos + 1, fn c -> c in @whitespace or c in [?/, ?>, ?=] end)
    names = [html |> binary_part(pos, stop - pos) |> String.downcase(:ascii) | names]
    after_name(html, stop, names)
  end

  defp after_name(html, pos, names) do
    case rest(html, pos) do
      "" -> :eof
      <<c, _::binary>> when c in @whitespace -> after_name(html, pos + 1, names)
      "/" <> _ -> self_closing(html, pos + 1, names)
      "=" <> _ -> before_value(html, pos + 1, names)
      ">" <> _ -> {:done, pos + 1, false, names}
      _name -> attribute_name(html, pos, names)
    end
  end

  defp before_value(html, pos, names) do
    case rest(html, pos) do
      "" -> :eof
      <<c, _::binary>> when c in @whitespace -> before_value(html, pos + 1, names)
      "\"" <> _ -> quoted(html, pos + 1, "\"", names)
      "'" <> _ -> quoted(html, pos + 1, "'", names)
      ">" <> _ -> {:done, pos + 1, false, names}
      _unquoted -> unquoted(html, pos, names)
    end
  end

  defp quoted(html, pos, quote, names) do
    case :binary.match(html, quote, scope: {pos, byte_size(html) - pos}) do
      :nomatch -> :eof
      {at, 1} -> after_quoted(html, at + 1, names)
    end
  end

  defp after_quoted(html, pos, names) do
    case rest(html, pos) do
      "" -> :eof
      <<c, _::binary>> when c in @whitespace -> before_name(html, pos + 1, names)
      "/" <> _ -> self_closing(html, pos + 1, names)
      ">" <> _ -> {:done, pos + 1, false, names}
      _missing_space -> before_name(html, pos, names)
    end
  end

  defp unquoted(html, pos, names) do
    stop = scan_until(html, pos, fn c -> c in @whitespace or c == ?> end)

    case rest(html, stop) do
      "" -> :eof
      ">" <> _ -> {:done, stop + 1, false, names}
      _whitespace -> before_name(html, stop + 1, names)
    end
  end

  defp self_closing(html, pos, names) do
    case rest(html, pos) do
      "" -> :eof
      ">" <> _ -> {:done, pos + 1, true, names}
      _other -> before_name(html, pos, names)
    end
  end

  # ── helpers ────────────────────────────────────────────────────────────────

  defp rest(html, pos) when pos >= byte_size(html), do: ""
  defp rest(html, pos), do: binary_part(html, pos, byte_size(html) - pos)

  defp scan_until(html, pos, stop?) do
    case html do
      <<_::binary-size(^pos), c, _::binary>> ->
        if stop?.(c), do: pos, else: scan_until(html, pos + 1, stop?)

      _end ->
        byte_size(html)
    end
  end
end
