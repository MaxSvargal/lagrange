defmodule LagrangeWeb.Shell.PartialMarkdown do
  @moduledoc """
  A prefix of a markdown document, repaired into a document.

  Model prose is drawn while it arrives, and a prefix can end inside a fence,
  table, link or delimiter run, rendering something the finished text will not
  say. Like `LagrangeWeb.Shell.PartialJson`, this repairs the text and
  lets the real parser (`MDEx`) parse it.

  ## The property this exists to hold

  Nothing already shown is taken away: a word the reader has seen must never
  disappear or move. Two examples:

    * `"```elixir\\ncode"` renders as a paragraph reading ```` ```elixir ````
      followed by `code`, and then, one byte later, as a code block reading
      `code`. The fence was *shown* and then unshown.
    * `"| a | b |"` is a paragraph reading `| a | b |` until its delimiter row
      arrives, at which point the pipes vanish and the words become cells.

  So the repair does two kinds of thing, and the distinction is the whole
  design:

    * **What is a prefix of the truth is closed.** An open fence gets its
      closing fence, an open emphasis run its partner, an open link its `)`.
      The words inside were going to be shown and are shown now, in the shape
      they will keep.
    * **What is not a prefix of the truth is cut.** A line holding only a list
      bullet, a heading's `#`, a lone `|`, a task box with no text yet: none of
      these is text that has arrived, and drawing them puts a character on the
      screen that the next delta deletes.

  ⚠️ Cutting shows less than the raw prefix, never less than a previous frame:
  only the tail is cut, and one delta later it has arrived or is still cut.

  ## What it does not do

  It does not reimplement CommonMark's delimiter-run rules: a `*` opens before
  a non-space and closes after one. A divergence costs one odd frame; settled
  text never comes through this module.
  """
  @moduledoc tier: :internal

  # Fenced code, per CommonMark: three or more backticks or tildes, indented by
  # at most three spaces. A backtick fence's info string may not contain a
  # backtick, which is what tells `` ```elixir `` apart from a code span.
  @fence ~r/^ {0,3}(?<marker>`{3,}|~{3,})(?<info>[^`]*)$/

  # A line holding markup and no text. Each of these is a construct whose
  # meaning arrives with the text after it, so drawing the marker alone draws a
  # character that the next delta removes: a bullet becomes a list item, a `#`
  # becomes a heading, a `|` becomes a cell wall.
  @marker ~r/^[ ]{0,3}(?:
      \#{1,6}
    | >+
    | [-*+]
    | \d{1,9}[.)]?
    | [-*+]\s+\[[ xX]?\]?
    | [-*_=]+
    | `{1,2}
    | ~{1,2}
    | \|
    )\s*$/x

  @doc """
  Repairs a prefix of a markdown document into the document it is becoming.

  Total: every binary has a repair, and the repair of a whole document is the
  document. A prefix holding nothing but markup repairs to `""`, which is the
  honest rendering of a delta that has not said anything yet.
  """
  @spec complete(term()) :: binary()
  def complete(text) when is_binary(text) do
    lines = String.split(text, "\n")

    case fence(lines, :out) do
      {:fence, marker} ->
        # Inside a fence nothing else applies: every character between the
        # fences is content, and the only thing missing is the fence itself.
        #
        # ⚠️ Except an arriving closing fence: a last line of only backticks is
        # dropped, or it would flash inside the code block for one delta.
        lines
        |> Enum.reverse()
        |> drop_partial_fence()
        |> Enum.reverse()
        |> Enum.join("\n")
        |> Kernel.<>("\n" <> marker)

      :out ->
        lines
        |> Enum.reverse()
        |> trim_markup()
        |> Enum.reverse()
        |> Enum.join("\n")
        |> inline()
    end
  end

  def complete(_other), do: ""

  # --- lines -----------------------------------------------------------------

  defp fence([], state), do: state

  defp fence([line | rest], :out) do
    case Regex.named_captures(@fence, line) do
      %{"marker" => marker} -> fence(rest, {:fence, marker})
      nil -> fence(rest, :out)
    end
  end

  defp fence([line | rest], {:fence, marker} = state) do
    <<char::binary-size(1), _::binary>> = marker

    if Regex.match?(~r/^ {0,3}#{char}{#{String.length(marker)},}\s*$/, line) do
      fence(rest, :out)
    else
      fence(rest, state)
    end
  end

  # ⚠️ Reversed lines, so this walks the tail. It stops at the first line that
  # carries text, which is what keeps a cut from reaching anything a previous
  # frame already showed.
  defp trim_markup([last | rest] = lines) do
    cond do
      String.trim(last) == "" -> trim_markup(rest)
      Regex.match?(@marker, last) -> trim_markup(rest)
      table_without_a_shape?(lines) -> trim_markup(rest)
      true -> lines
    end
  end

  defp trim_markup([]), do: []

  defp drop_partial_fence([last | rest] = lines) do
    if Regex.match?(~r/^[ ]{0,3}[`~]+\s*$/, last), do: rest, else: lines
  end

  defp drop_partial_fence([]), do: []

  # A table's header row is a paragraph until its delimiter row arrives, and a
  # paragraph of pipes is not what the finished document says. `MDEx` is asked
  # rather than told: the run of trailing pipe lines is parsed on its own, and
  # if what comes back is not a table then the table has not formed yet.
  defp table_without_a_shape?([last | _rest] = reversed) do
    if Regex.match?(~r/^ {0,3}\|/, last) do
      run =
        reversed
        |> Enum.take_while(&Regex.match?(~r/^ {0,3}\|/, &1))
        |> Enum.reverse()
        |> Enum.join("\n")

      not table?(run)
    else
      false
    end
  end

  defp table?(run) do
    case MDEx.parse_document(run, extension: [table: true]) do
      {:ok, %MDEx.Document{nodes: [%MDEx.Table{} | _rest]}} -> true
      _not_a_table -> false
    end
  end

  # --- the last block's inline constructs ------------------------------------

  # Only the last block is repaired. An unclosed run in an earlier block is
  # already settled -- CommonMark ended it at the blank line and drew it
  # literally -- and closing it now would rewrite text the reader has read.
  defp inline(text) do
    {head, block} = split_block(text)

    case scan(block, 0, byte_size(block), nil, [], []) do
      {:cut, at} -> inline(head <> binary_part(block, 0, at))
      {:close, suffix} -> head <> block <> suffix
    end
  end

  defp split_block(text) do
    case :binary.matches(text, "\n\n") do
      [] ->
        {"", text}

      matches ->
        {at, len} = List.last(matches)
        {binary_part(text, 0, at + len), binary_part(text, at + len, byte_size(text) - at - len)}
    end
  end

  # One pass, left to right, tracking what is open: a code span, a run of
  # link brackets, and a stack of emphasis delimiter runs. The scan returns
  # either a byte offset to cut back to or the text to append.
  defp scan(block, at, size, code, links, delims)

  defp scan(_block, at, size, code, links, delims) when at >= size do
    settle(size, code, links, delims)
  end

  defp scan(block, at, size, code, links, delims) do
    case :binary.at(block, at) do
      ?\\ when code == nil ->
        # An escape takes the next byte with it, whatever it is. A trailing
        # backslash escapes nothing yet, so it is cut.
        if at + 1 >= size, do: {:cut, at}, else: scan(block, at + 2, size, code, links, delims)

      ?` ->
        backticks(block, at, size, code, links, delims)

      _other when code != nil ->
        scan(block, at + 1, size, code, links, delims)

      ?[ ->
        scan(block, at + 1, size, code, [{:bracket, at} | links], delims)

      ?] ->
        close_bracket(block, at, size, links, delims)

      ?) ->
        case links do
          [{:paren, _at} | rest] -> scan(block, at + 1, size, code, rest, delims)
          _no_link -> scan(block, at + 1, size, code, links, delims)
        end

      char when char in [?*, ?_] ->
        emphasis(block, at, size, links, delims, char)

      _text ->
        scan(block, at + 1, size, code, links, delims)
    end
  end

  defp backticks(block, at, size, code, links, delims) do
    len = run(block, at, size, ?`)

    case code do
      nil -> scan(block, at + len, size, {len, at}, links, delims)
      {^len, _opened} -> scan(block, at + len, size, nil, links, delims)
      _shorter_or_longer -> scan(block, at + len, size, code, links, delims)
    end
  end

  defp close_bracket(block, at, size, links, delims) do
    case links do
      [{:bracket, opened} | rest] ->
        cond do
          # ⚠️ Nothing follows the `]` yet, so whether this is a link is the
          # next byte's business. Drawn now it shows brackets the finished text
          # will not have.
          at + 1 >= size ->
            {:cut, opened}

          :binary.at(block, at + 1) == ?( ->
            scan(block, at + 2, size, nil, [{:paren, at + 1} | rest], delims)

          true ->
            scan(block, at + 1, size, nil, rest, delims)
        end

      _no_bracket ->
        scan(block, at + 1, size, nil, links, delims)
    end
  end

  # ⚠️ Simplified flanking: a run followed by a space or nothing opens nothing,
  # and one preceded by a space closes nothing, so `"a * b"` stays literal.
  defp emphasis(block, at, size, links, delims, char) do
    len = run(block, at, size, char)
    after_run = at + len

    opens? = after_run < size and not space?(:binary.at(block, after_run))
    closes? = at > 0 and not space?(:binary.at(block, at - 1))

    cond do
      closes? and match?([{^char, _len, _at} | _rest], delims) ->
        [{^char, open_len, open_at} | rest] = delims

        # A shorter closer takes what it can and leaves the rest open:
        # `**word*` is one asterisk short of strong, not a delimiter that
        # cancelled two.
        if open_len > len do
          scan(block, after_run, size, nil, links, [{char, open_len - len, open_at} | rest])
        else
          scan(block, after_run, size, nil, links, rest)
        end

      opens? ->
        scan(block, after_run, size, nil, links, [{char, len, at} | delims])

      # ⚠️ A run that ends the block and closes nothing is a delimiter whose
      # partner has not arrived. It is cut rather than left: `"Hello **"` draws
      # two asterisks that the next delta turns into emphasis and removes.
      after_run >= size ->
        {:cut, at}

      true ->
        scan(block, after_run, size, nil, links, delims)
    end
  end

  defp run(block, at, size, char) do
    if at < size and :binary.at(block, at) == char,
      do: 1 + run(block, at + 1, size, char),
      else: 0
  end

  defp space?(byte), do: byte in ~c" \t\n"

  # What is open at the end of the block, in the order that decides it. A cut
  # is always taken first and the scan runs again on the shorter text, because
  # cutting a bracket takes whatever was opened inside it with it.
  defp settle(size, code, links, delims) do
    cond do
      # A code span with nothing in it yet is a marker, not content.
      match?({_len, _at}, code) and elem(code, 1) + elem(code, 0) == size ->
        {:cut, elem(code, 1)}

      code != nil ->
        {:close, String.duplicate("`", elem(code, 0))}

      # A label with no destination is not a link yet, and drawn raw it shows a
      # bracket the finished text does not have.
      bracket = List.keyfind(links, :bracket, 0) ->
        {:cut, elem(bracket, 1)}

      match?([{:paren, _at} | _rest], links) ->
        {:close, ")"}

      match?([{_char, _len, _at} | _rest], delims) and ended_on_a_delimiter?(delims, size) ->
        {:cut, elem(hd(delims), 2)}

      delims != [] ->
        {:close,
         Enum.map_join(delims, "", fn {char, len, _at} -> String.duplicate(<<char>>, len) end)}

      true ->
        {:close, ""}
    end
  end

  defp ended_on_a_delimiter?([{_char, len, at} | _rest], size), do: at + len >= size
end
