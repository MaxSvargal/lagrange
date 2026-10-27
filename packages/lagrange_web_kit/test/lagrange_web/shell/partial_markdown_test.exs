defmodule LagrangeWeb.Shell.PartialMarkdownTest do
  @moduledoc """
  `stream-the-chat-as-one-conversation` 6.1 — a prefix renders as the document
  it is becoming.

  ## The oracle is monotonicity, not a fixed rendering

  There is no table of "correct" repairs to assert against: what a half-arrived
  sentence *should* look like is a judgement, and pinning one rendering per
  prefix would grade this module against itself. What is not a judgement is the
  promise the surface makes to a reader -- **nothing already shown is taken
  away** -- and that is a relation between consecutive frames, which is exactly
  what a property can hold.

  So the property walks every prefix of a generated document and asserts that
  the text of prefix *n* is a prefix of the text of prefix *n+1*. A repair that
  draws a stray `*`, a fence, or a row of pipes fails it at the delta that takes
  them away again, which is the defect stated as the reader meets it.

  ## Why the comparison normalises whitespace

  The rendered text is read out of the HTML, and HTML block boundaries move
  whitespace around for reasons no reader sees: a list going from tight to loose
  rewrites every newline in it, and closing a code fence appends one. `FR-016/S5`
  is about *what is shown*, so the comparison collapses runs of whitespace and
  trims the ends. A word disappearing, changing place, or being cut in half
  still fails.

  ## What the generator writes, and what it does not

  Paragraphs, ATX headings, fenced code, bullet and ordered lists, block quotes
  and pipe tables, with emphasis, strong, code spans and inline links inside
  them. Those are `D5`'s named cases plus what a role's prose actually contains.

  ⚠️ **Images are deliberately absent.** An image contributes no rendered text
  at all -- its alt text is an attribute -- so `![a](u)` goes from showing `!`
  to showing nothing, and no repair of the markdown can prevent that. It is out
  of the grammar rather than papered over, and the reason is recorded here
  because an empty generator case is otherwise indistinguishable from an
  oversight.
  """
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias LagrangeWeb.Shell.PartialMarkdown

  # The renderer's own options, so this grades the document the transcript
  # draws rather than a default configuration nothing uses.
  @options [
    extension: [strikethrough: true, table: true, autolink: true, tasklist: true],
    render: [escape: true, hardbreaks: true]
  ]

  describe "every prefix renders as the document it is becoming (6.1, `studio/FR-016/S5`)" do
    @tag subject: "LagrangeWeb.Shell.PartialMarkdown/nothing-frame-shows-taken-away"
    property "nothing a frame shows is taken away by the next one" do
      check all(document <- document()) do
        frames =
          document
          |> prefixes()
          |> Enum.map(&{&1, text(&1)})

        for [{shown, before}, {grown, later}] <- Enum.chunk_every(frames, 2, 1, :discard) do
          assert String.starts_with?(later, before),
                 """
                 a repaired prefix showed text that the next delta took away.

                 prefix:  #{inspect(shown)}
                 repair:  #{inspect(PartialMarkdown.complete(shown))}
                 showed:  #{inspect(before)}

                 next:    #{inspect(grown)}
                 repair:  #{inspect(PartialMarkdown.complete(grown))}
                 shows:   #{inspect(later)}
                 """
        end
      end
    end

    @tag subject: "LagrangeWeb.Shell.PartialMarkdown/repaired-prefix-document-renderer-accepts"
    property "every repaired prefix is a document the renderer accepts" do
      check all(document <- document()) do
        for prefix <- prefixes(document) do
          repaired = PartialMarkdown.complete(prefix)

          assert {:ok, _html} = MDEx.to_html(repaired, @options)
        end
      end
    end

    # ⚠️ The other end of the property, and it is not implied by it. A repair
    # that returned `""` for everything is perfectly monotone.
    @tag subject: "LagrangeWeb.Shell.PartialMarkdown/document-finished-arriving-left-saying"
    property "a document that has finished arriving is left saying what it says" do
      check all(document <- document()) do
        assert text(document) == render(document)
      end
    end
  end

  describe "what a prefix is cut back to, and what it is closed with" do
    @tag subject: "LagrangeWeb.Shell.PartialMarkdown/open-fence-closed-content-code"
    test "an open fence is closed, so its content is code and not a paragraph" do
      assert text("```elixir\ndef f(x)") == "def f(x)"
    end

    @tag subject: "LagrangeWeb.Shell.PartialMarkdown/closing-fence-still-arriving-not"
    test "a closing fence that is still arriving is not shown as code" do
      assert text("```\ncode\n``") == "code"
    end

    @tag subject: "LagrangeWeb.Shell.PartialMarkdown/tables-header-not-shown-until"
    test "a table's header is not shown until its delimiter row arrives" do
      assert text("| name | id |") == ""
      assert text("| name | id |\n|---|---|") == "name id"
    end

    @tag subject: "LagrangeWeb.Shell.PartialMarkdown/bullet-nothing-after-not-line"
    test "a bullet with nothing after it is not a line of the document" do
      assert text("- one\n- ") == "one"
    end

    @tag subject: "LagrangeWeb.Shell.PartialMarkdown/emphasis-run-no-partner-yet"
    test "an emphasis run that has no partner yet is closed, not drawn" do
      assert text("Hello **wor") == "Hello wor"
    end

    @tag subject: "LagrangeWeb.Shell.PartialMarkdown/delimiter-ends-prefix-cut-rather"
    test "a delimiter that ends the prefix is cut rather than shown" do
      assert text("Hello **") == "Hello"
    end

    @tag subject: "LagrangeWeb.Shell.PartialMarkdown/asterisk-between-two-spaces-text"
    test "an asterisk between two spaces is text and stays text" do
      assert text("a * b") == "a * b"
    end

    @tag subject: "LagrangeWeb.Shell.PartialMarkdown/label-whose-destination-not-arrived"
    test "a label whose destination has not arrived is not shown in brackets" do
      assert text("see [the guide") == "see"
      assert text("see [the guide](http") == "see the guide"
    end

    @tag subject: "LagrangeWeb.Shell.PartialMarkdown/unterminated-code-span-closed-rather"
    test "an unterminated code span is closed rather than left as backticks" do
      assert text("run `mix tes") == "run mix tes"
    end

    @tag subject: "LagrangeWeb.Shell.PartialMarkdown/trailing-backslash-escapes-nothing-yet"
    test "a trailing backslash escapes nothing yet" do
      assert text("a line\\") == "a line"
    end
  end

  # --- helpers ---------------------------------------------------------------

  defp text(markdown), do: render(PartialMarkdown.complete(markdown))

  defp render(markdown) do
    {:ok, html} = MDEx.to_html(markdown, @options)

    html
    |> LazyHTML.from_fragment()
    |> LazyHTML.text()
    |> String.split()
    |> Enum.join(" ")
  end

  defp prefixes(document) do
    graphemes = String.graphemes(document)

    for length <- 0..length(graphemes) do
      graphemes |> Enum.take(length) |> Enum.join()
    end
  end

  # --- the grammar -----------------------------------------------------------

  defp document do
    gen all(blocks <- list_of(block(), min_length: 1, max_length: 3)) do
      Enum.join(blocks, "\n\n")
    end
  end

  defp block do
    one_of([paragraph(), heading(), fence(), bullets(), ordered(), quoted(), table()])
  end

  defp paragraph, do: sentence()

  defp heading do
    gen all(level <- integer(1..3), words <- sentence()) do
      String.duplicate("#", level) <> " " <> words
    end
  end

  defp fence do
    gen all(lines <- list_of(word(), min_length: 1, max_length: 3)) do
      "```elixir\n" <> Enum.join(lines, "\n") <> "\n```"
    end
  end

  defp bullets do
    gen all(items <- list_of(sentence(), min_length: 1, max_length: 3)) do
      Enum.map_join(items, "\n", &("- " <> &1))
    end
  end

  defp ordered do
    gen all(items <- list_of(sentence(), min_length: 1, max_length: 3)) do
      items
      |> Enum.with_index(1)
      |> Enum.map_join("\n", fn {item, index} -> "#{index}. #{item}" end)
    end
  end

  defp quoted do
    gen all(words <- sentence()) do
      "> " <> words
    end
  end

  defp table do
    gen all(rows <- list_of(word(), min_length: 1, max_length: 2), header <- word()) do
      "| #{header} | id |\n|---|---|\n" <>
        Enum.map_join(rows, "\n", &"| #{&1} | 1 |")
    end
  end

  defp sentence do
    gen all(parts <- list_of(inline(), min_length: 1, max_length: 4)) do
      Enum.join(parts, " ")
    end
  end

  defp inline do
    gen all(word <- word(), shape <- member_of([:plain, :emphasis, :strong, :code, :link])) do
      case shape do
        :plain -> word
        :emphasis -> "*#{word}*"
        :strong -> "**#{word}**"
        :code -> "`#{word}`"
        :link -> "[#{word}](http://example.test/#{word})"
      end
    end
  end

  defp word, do: member_of(~w(alpha beta gamma delta epsilon zeta eta theta))
end
