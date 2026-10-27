defmodule LagrangeWeb.Shell.WordSpans do
  @moduledoc """
  Wraps each word of a still-arriving document in its own element, so the
  entrance plays on the words that just appeared and on nothing else.

  ## Why the split is on the AST and not on the text or on the HTML

  Splitting the markdown *source* would put markup between a delimiter and what
  it delimits -- `**word**` becomes `**<span>word</span>**` and stops being
  strong. Splitting the rendered *HTML* means finding the text between tags,
  which is parsing the document a second time, per delta, to recover what the
  parse already knew. The AST is where a run of text is already separated from
  the markup around it, so that is where the words are taken.

  ## Only `MDEx.Text`, and that is the whole rule

  A `MDEx.Code`, a `MDEx.CodeBlock`, a `MDEx.HtmlInline` and a `MDEx.HtmlBlock`
  each carry a `literal` too, and none of them is text. Their bytes are
  rendered as the thing they are -- escaped, in a `<code>`, verbatim -- and a
  word boundary inside them is not a word boundary the reader sees. Splitting
  one is how the drawn document stops being the document
  (`word_spans_test.exs`, "the same document, with its words made addressable").

  ## The rendered HTML does not change

  The spans are `MDEx.Raw` nodes, which `MDEx` writes out literally even under
  `render: [escape: true]` -- so the wrapped document goes through the SAME
  renderer, with the same options, as the settled row. Removing the spans from
  the result yields `MDEx.to_html/2`'s own output byte for byte, which is D5's
  invariant and is graded as a property over generated markdown.

  ⚠️ `MDEx.Raw` is never escaped, so nothing from a model may reach one; the
  only literals written here are the two constants below.
  """
  @moduledoc tier: :internal

  @class "ax-word"

  # ⚠️ The class is only the stylesheet's hook; nothing may locate an element
  # by it, so an arriving word also carries this `data-part`.
  @part "prose-word"

  @doc """
  The same document, with every word of its text nodes wrapped in a
  `span.#{@class}`. Whitespace between words is left exactly as it was.
  """
  @spec wrap(MDEx.Document.t()) :: MDEx.Document.t()
  def wrap(%MDEx.Document{} = document), do: walk(document)

  @doc "The class an arriving word carries, which is the stylesheet's hook."
  @spec class() :: binary()
  def class, do: @class

  @doc "The role an arriving word plays, which is what a test anchors on."
  @spec part() :: binary()
  def part, do: @part

  defp walk(%{nodes: nodes} = node) when is_list(nodes) do
    %{node | nodes: Enum.flat_map(nodes, &split/1)}
  end

  defp walk(node), do: node

  # ⚠️ The separators are kept as their own text nodes rather than rebuilt from
  # a join: a paragraph holds the spaces its author typed, and `a  b` renders
  # with both of them.
  defp split(%MDEx.Text{literal: literal} = node) when is_binary(literal) do
    case Regex.split(~r/(\s+)/, literal, include_captures: true, trim: true) do
      [] -> [node]
      parts -> Enum.flat_map(parts, &piece/1)
    end
  end

  defp split(node), do: [walk(node)]

  defp piece(chunk) do
    if String.trim(chunk) == "" do
      [%MDEx.Text{literal: chunk}]
    else
      [
        %MDEx.Raw{literal: ~s(<span class="#{@class}" data-part="#{@part}">)},
        %MDEx.Text{literal: chunk},
        %MDEx.Raw{literal: "</span>"}
      ]
    end
  end
end
