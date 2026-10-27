defmodule LagrangeWeb.Shell.WordSpansTest do
  @moduledoc """
  The words of an arriving row are made addressable without the document
  changing (`design.md` D5;
  `studio/FR-054`).

  ## The property, and why it is the one that matters

  A reader watches a document arrive and is then left with a settled one. The
  arriving render carries per-word spans and the settled render does not, so
  they are two renderers -- and two renderers of the same text are two chances
  to disagree. D5 states the invariant that stops them: **strip the word spans
  from the streaming render and what is left is `MDEx.to_html/2`'s own output,
  byte for byte.** Anything the wrapper loses, reorders, re-escapes or unwraps
  is a document the reader watched and did not end up with.

  Byte identity, not text equivalence: a `<em>` that became a `<strong>`, a
  `&amp;` that became an `&`, a list that went from tight to loose all pass a
  rendered-text comparison and are all defects here.

  ## The grammar is wider than 6.1's

  The repair pass could only be graded on documents whose prefixes are
  documents. This property has no such constraint -- it renders the whole text
  both ways -- so the generator adds what those exclusions cost: inline code
  and fenced code (whose literals are NOT text and must not be split), raw HTML
  (which `escape: true` renders as visible characters and which must not be
  split either), apostrophes and ampersands and angle brackets, and runs of
  more than one space.
  """
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias LagrangeWeb.Shell.WordSpans

  @extension [strikethrough: true, table: true, autolink: true, tasklist: true]
  @options [extension: @extension, render: [escape: true, hardbreaks: true]]

  describe "the same document, with its words made addressable (6.2, studio/FR-054/S1)" do
    @tag subject: "LagrangeWeb.Shell.WordSpans/stripping-word-spans-leaves-renderers"
    property "stripping the word spans leaves the renderer's own output" do
      check all(markdown <- document()) do
        assert strip(streamed(markdown)) == settled(markdown),
               """
               the streaming render is not the settled one.

               markdown: #{inspect(markdown)}
               streamed: #{inspect(streamed(markdown))}
               stripped: #{inspect(strip(streamed(markdown)))}
               settled:  #{inspect(settled(markdown))}
               """
      end
    end

    @tag subject: "LagrangeWeb.Shell.WordSpans/word-text-inside-span"
    property "every word of the text is inside a span" do
      check all(markdown <- document()) do
        for word <- spanned(streamed(markdown)) do
          refute word =~ ~r/[<>]/,
                 "a span was opened around markup rather than around a word: #{inspect(word)}"
        end
      end
    end
  end

  describe "what is a word, and what only looks like one" do
    @tag subject: "LagrangeWeb.Shell.WordSpans/word-paragraph-carries-own-span"
    test "each word of a paragraph carries its own span" do
      assert streamed("alpha beta") ==
               ~s(<p><span class="ax-word" data-part="prose-word">alpha</span> ) <>
                 ~s(<span class="ax-word" data-part="prose-word">beta</span></p>)
    end

    @tag subject: "LagrangeWeb.Shell.WordSpans/spaces-author-typed-spaces-drawn"
    test "the spaces an author typed are the spaces that are drawn" do
      assert streamed("alpha  beta") =~
               ~s(</span>  <span class="ax-word" data-part="prose-word">beta</span>)
    end

    # ⚠️ The fault this change names: a code span's literal reads like text and
    # is not. Splitting it would put markup inside `<code>` -- the reader would
    # see a `<code>` element whose content is not what was written.
    @tag subject: "LagrangeWeb.Shell.WordSpans/code-spans-content-left-whole"
    test "a code span's content is left whole" do
      assert streamed("run `mix test now`") =~ "<code>mix test now</code>"
    end

    @tag subject: "LagrangeWeb.Shell.WordSpans/fenced-blocks-content-left-whole"
    test "a fenced block's content is left whole" do
      assert streamed("```\nalpha beta\n```") =~ "<pre><code>alpha beta\n</code></pre>"
    end

    # ⚠️ `escape: true` is the transcript's security property:
    # markup a model writes is read as text and no element it names enters the
    # document. A wrapper that split raw HTML would be writing that markup back
    # in around it.
    @tag subject: "LagrangeWeb.Shell.WordSpans/markup-model-wrote-still-escaped"
    test "markup a model wrote is still escaped, and is not a word" do
      html = streamed("<b>alpha</b>")

      assert html =~ "&lt;b&gt;"
      refute html =~ "<b>"
    end

    @tag subject: "LagrangeWeb.Shell.WordSpans/emphasis-still-wraps-word-wrapped"
    test "emphasis still wraps the word it wrapped" do
      assert streamed("*alpha*") =~
               ~s(<em><span class="ax-word" data-part="prose-word">alpha</span></em>)
    end
  end

  # --- the two renders -------------------------------------------------------

  defp settled(markdown) do
    {:ok, html} = MDEx.to_html(markdown, @options)
    html
  end

  defp streamed(markdown) do
    {:ok, document} = MDEx.parse_document(markdown, extension: @extension)
    {:ok, html} = MDEx.to_html(WordSpans.wrap(document), @options)
    html
  end

  # ⚠️ A literal `</span>` in the source cannot be confused with one of these:
  # `escape: true` has already turned it into `&lt;/span&gt;` by the time this
  # runs, in every context the generator can put it in.
  defp strip(html) do
    html
    |> String.replace(~s(<span class="#{WordSpans.class()}" data-part="#{WordSpans.part()}">), "")
    |> String.replace("</span>", "")
  end

  defp spanned(html) do
    ~r|<span class="#{WordSpans.class()}" data-part="#{WordSpans.part()}">(.*?)</span>|
    |> Regex.scan(html)
    |> Enum.map(fn [_whole, word] -> word end)
  end

  # --- the grammar -----------------------------------------------------------

  defp document do
    gen all(blocks <- list_of(block(), min_length: 1, max_length: 5)) do
      Enum.join(blocks, "\n\n") <> "\n"
    end
  end

  defp block do
    one_of([
      inlines(),
      map({integer(1..3), inlines()}, fn {level, text} ->
        String.duplicate("#", level) <> " " <> text
      end),
      map(inlines(), &("> " <> &1)),
      map(list_of(inlines(), min_length: 1, max_length: 3), fn items ->
        Enum.map_join(items, "\n", &("- " <> &1))
      end),
      map(list_of(inlines(), min_length: 1, max_length: 3), fn items ->
        items |> Enum.with_index(1) |> Enum.map_join("\n", fn {i, n} -> "#{n}. #{i}" end)
      end),
      map(
        list_of(word(), min_length: 1, max_length: 4),
        &("```\n" <> Enum.join(&1, " ") <> "\n```")
      ),
      map(list_of(word(), length: 4), fn [a, b, c, d] ->
        "| #{a} | #{b} |\n| --- | --- |\n| #{c} | #{d} |"
      end)
    ])
  end

  defp inlines do
    gen all(parts <- list_of(inline(), min_length: 1, max_length: 6)) do
      Enum.join(parts, " ")
    end
  end

  defp inline do
    one_of([
      word(),
      map(word(), &("*" <> &1 <> "*")),
      map(word(), &("**" <> &1 <> "**")),
      map(word(), &("~~" <> &1 <> "~~")),
      map({word(), word()}, fn {a, b} -> "`" <> a <> "  " <> b <> "`" end),
      map({word(), word()}, fn {a, b} -> "[" <> a <> "](https://example.com/" <> b <> ")" end),
      constant("<b>bold</b>"),
      constant("don't"),
      constant("alpha  beta"),
      constant("a & b"),
      constant("1 < 2"),
      constant("https://example.com/auto")
    ])
  end

  defp word, do: member_of(~w(alpha beta gamma delta epsilon zeta eta theta))
end
