defmodule LagrangeCanvas.FoldTest do
  @moduledoc """
  The server-side fold of a person's edits.

  The frame names an element `"<variantId>:<n>"`, counted in the parse5
  tokenizer's order. The documents below are chosen where a spec tree builder
  would count differently -- an implied `</p>`, a foster-parented table child, a
  `<title>` in the body, markup inside RCDATA -- because those are where a fold
  counting LazyHTML's tree would edit the wrong element.
  """
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias LagrangeCanvas.Fold
  alias LagrangeCanvas.Fold.Scanner

  @v "variant-1"

  @open """
  <!doctype html>
  <html lang="en">
    <head><meta charset="utf-8" /><title>Design</title></head>
    <body>\
  """

  @close """
  </body>
  </html>\
  """

  defp design_document(body \\ "<main></main>"), do: @open <> body <> @close

  defp edit(seq, n, property, value),
    do: %{seq: seq, identity: "#{@v}:#{n}", property: property, value: value}

  defp doc(body), do: "<!doctype html><html><head></head><body>" <> body <> "</body></html>"

  defp text_of(html, selector) do
    html |> LazyHTML.from_document() |> LazyHTML.query(selector) |> LazyHTML.text()
  end

  describe "no edits (design/FR-035/S2)" do
    @tag subject: "LagrangeCanvas.Fold.fold/3/same-binary-comes-back"
    test "the same binary comes back" do
      document = design_document()
      assert Fold.fold(document, [], @v) === document
    end

    @tag subject: "LagrangeCanvas.Fold.fold/3/any-document"
    property "for any document" do
      check all(document <- document_gen()) do
        assert Fold.fold(document, [], @v) === document
      end
    end
  end

  describe "counting in token order" do
    @tag subject: "LagrangeCanvas.Fold.fold/3/implied-p-does-not-shift"
    test "an implied </p> does not shift the count" do
      folded = Fold.fold(doc("<p>one<div>two</div>"), [edit(1, 1, "text", "TWO")], @v)
      assert text_of(folded, "div") == "TWO"
      assert text_of(folded, "p") == "one"
    end

    @tag subject: "LagrangeCanvas.Fold.fold/3/foster-parented-table-child-keeps"
    test "a foster-parented table child keeps its source position" do
      source = doc("<table><tr><td>x</td></tr><div>y</div></table>")
      folded = Fold.fold(source, [edit(1, 3, "text", "z")], @v)

      assert text_of(folded, "div") == "z"
      assert text_of(folded, "td") == "x"
    end

    @tag subject: "LagrangeCanvas.Fold.fold/3/title-body-counted-where-stands"
    test "a <title> in the body is counted where it stands" do
      folded =
        Fold.fold(doc("<p>a</p><title>t</title><p>b</p>"), [edit(1, 2, "text", "B")], @v)

      assert folded =~ "<p>B</p>"
      assert folded =~ "<p>a</p>"
    end

    @tag subject: "LagrangeCanvas.Fold.Scanner.starts/1/tags-inside-rcdata-rawtext-not"
    test "tags inside RCDATA and RAWTEXT are not elements" do
      source = doc("<textarea><p>no</p></textarea><style>a<b{}</style><p>yes</p>")
      assert length(Scanner.starts(source)) == 3

      folded = Fold.fold(source, [edit(1, 2, "text", "YES")], @v)
      assert folded =~ "<p>YES</p>"
      assert folded =~ "&lt;p&gt;no&lt;/p&gt;" or folded =~ "<p>no</p></textarea>"
    end

    @tag subject: "LagrangeCanvas.Fold.Scanner.starts/1/head-elements-counted-html-head"
    test "head elements are counted, html/head/body are not" do
      starts = Scanner.starts(design_document("<main><h1>x</h1></main>"))
      assert Enum.map(starts, & &1.name) == ~w(meta title main h1)
    end

    @tag subject: "LagrangeCanvas.Fold.Scanner.starts/1/comments-doctype-bogus-comments-passed"
    test "comments, a doctype and bogus comments are passed over" do
      source = doc("<!-- <p>no</p> --><!--><?php <p> ?><p>yes</p>")
      assert Enum.map(Scanner.starts(source), & &1.name) == ["p"]
    end

    @tag subject: "LagrangeCanvas.Fold.fold/3/element-already-carries-data-axonn"
    test "an element that already carries data-axonn-element keeps it and takes no number" do
      source = doc(~s(<p data-axonn-element="keep">a</p><p>b</p>))

      folded =
        Fold.fold(
          source,
          [edit(1, 0, "text", "B"), %{seq: 2, identity: "keep", property: "text", value: "A"}],
          @v
        )

      assert folded =~ ~s(>A</p>)
      assert folded =~ "<p>B</p>"
    end

    @tag subject: "LagrangeCanvas.Fold.Scanner.starts/1/nested-markup-scanner-counts-every"
    property "on nested markup the scanner counts every element LazyHTML builds" do
      check all(body <- markup_gen()) do
        source = doc(body)

        built =
          source
          |> LazyHTML.from_document()
          |> LazyHTML.query("body *")
          |> Enum.count()

        assert length(Scanner.starts(source)) == built
      end
    end
  end

  describe "the operations" do
    @tag subject: "LagrangeCanvas.Fold.fold/3/style-write-no-class-expresses"
    test "a style write no class expresses replaces the longhands and leaves other declarations" do
      source = doc(~s(<div style="color: red; margin: 0">x</div>))
      folded = Fold.fold(source, [edit(1, 0, "padding", "4px 8px")], @v)

      assert folded =~ "margin: 0;"
      assert folded =~ "padding-top: 4px 8px;"
      assert folded =~ "padding-left: 4px 8px;"
      refute folded =~ "class="
    end

    @tag subject: "LagrangeCanvas.Fold.fold/3/style-write-class-expresses-becomes"
    test "a style write a class expresses becomes that class, and other declarations stay" do
      source = doc(~s(<div class="flex" style="color: red; padding-top: 1px">x</div>))
      folded = Fold.fold(source, [edit(1, 0, "padding", "8px")], @v)

      assert folded =~ ~s(class="flex p-[8px]")
      assert folded =~ ~s(style="color: red;")
    end

    @tag subject: "LagrangeCanvas.Fold.fold/3/only-last-write-style-id"
    test "only the last write of a style id on an element is folded" do
      source = doc(~s(<div class="p-2">x</div>))
      edits = [edit(1, 0, "padding", "8px"), edit(2, 0, "padding", "var(--spacing-gutter)")]

      assert Fold.fold(source, edits, @v) =~ ~s(class="p-gutter")
    end

    @tag subject: "LagrangeCanvas.Fold.fold/3/class-edit-elements-class-list"
    test "a class edit is the element's class list (design/FR-314/S1)" do
      source = doc(~s(<div class="p-2 text-lg">x</div>))
      folded = Fold.fold(source, [edit(1, 0, "class", "p-2 md:p-6 text-lg")], @v)

      assert folded =~ ~s(class="p-2 md:p-6 text-lg")
    end

    @tag subject: "LagrangeCanvas.Fold.fold/3/empty-class-edit-removes-attribute"
    test "an empty class edit removes the attribute" do
      folded = Fold.fold(doc(~s(<div class="p-2">x</div>)), [edit(1, 0, "class", "")], @v)
      refute folded =~ "class="
    end

    @tag subject: "LagrangeCanvas.Fold.fold/3/empty-style-write-clears-longhands"
    test "an empty style write clears the longhands, and an empty style goes" do
      source = doc(~s(<div style="background-color: red">x</div>))
      folded = Fold.fold(source, [edit(1, 0, "background", "")], @v)
      refute folded =~ "style="
    end

    @tag subject: "LagrangeCanvas.Fold.fold/3/value-equal-root-token-binds"
    test "a value equal to a :root token binds to the token" do
      source =
        "<!doctype html><html><head><style>:root{--brand: #FF0000}</style></head>" <>
          "<body><div>x</div></body></html>"

      folded = Fold.fold(source, [edit(1, 1, "color", "#ff0000")], @v)
      assert folded =~ ~s|class="text-(color:--brand)"|
    end

    @tag subject: "LagrangeCanvas.Fold.fold/3/content-writes-set-attribute"
    test "content writes set the attribute" do
      folded = Fold.fold(doc(~s(<img src="a.png">)), [edit(1, 0, "alt", "a cat")], @v)
      assert folded =~ ~s(alt="a cat")
    end

    @tag subject: "LagrangeCanvas.Fold.fold/3/order-moves-element-among-element"
    test "order moves an element among its element siblings" do
      source = doc("<ul><li>a</li><li>b</li><li>c</li></ul>")

      up = Fold.fold(source, [edit(1, 2, "order", "up")], @v)
      assert up =~ "<li>b</li><li>a</li><li>c</li>"

      down = Fold.fold(source, [edit(1, 1, "order", "down")], @v)
      assert down =~ "<li>b</li><li>a</li><li>c</li>"
    end

    @tag subject: "LagrangeCanvas.Fold.fold/3/edit-no-element-skipped-rest"
    test "an edit with no element is skipped, the rest still apply" do
      folded =
        Fold.fold(doc("<p>a</p>"), [edit(1, 9, "text", "gone"), edit(2, 0, "text", "A")], @v)

      assert folded =~ "<p>A</p>"
      refute folded =~ "gone"
    end

    @tag subject: "LagrangeCanvas.Fold.missed/3/edits-with-no-element"
    test "missed/3 names the edits that found no element" do
      edits = [edit(1, 9, "text", "gone"), edit(2, 0, "text", "A"), edit(3, 7, "class", "x")]
      assert Fold.missed(doc("<p>a</p>"), edits, @v) == [1, 3]
      assert Fold.missed(doc("<p>a</p>"), [], @v) == []
    end

    @tag subject: "LagrangeCanvas.Fold.fold/3/no-fold-marker-left-output"
    test "no fold marker is left in the output and the doctype is kept" do
      folded = Fold.fold(doc("<p>a</p>"), [edit(1, 0, "text", "b")], @v)
      refute folded =~ "data-axonn-fold"
      assert folded =~ ~r/\A<!doctype html>/i
    end
  end

  describe "order of application" do
    @tag subject: "LagrangeCanvas.Fold.fold/3/later-seq-wins-whatever-order"
    property "the later seq wins, whatever order the edits arrive in" do
      check all(
              values <-
                list_of(string(:alphanumeric, min_length: 1), min_length: 1, max_length: 6),
              shuffle_seed <- integer()
            ) do
        edits =
          values |> Enum.with_index(1) |> Enum.map(fn {v, seq} -> edit(seq, 0, "text", v) end)

        :rand.seed(:exsss, {shuffle_seed, 1, 2})
        folded = Fold.fold(doc("<p>start</p>"), Enum.shuffle(edits), @v)

        assert text_of(folded, "p") == List.last(values)
      end
    end

    @tag subject: "LagrangeCanvas.Fold.fold/3/folding-independent-lists-order"
    property "folding is independent of the list's order" do
      check all(
              document <- document_gen(),
              edits <- edits_gen(),
              shuffle_seed <- integer()
            ) do
        :rand.seed(:exsss, {shuffle_seed, 3, 4})
        assert Fold.fold(document, Enum.shuffle(edits), @v) == Fold.fold(document, edits, @v)
      end
    end
  end

  # ── generators ──────────────────────────────────────────────────────────────

  describe "structure and reversals (design/FR-313)" do
    @row ~s(<div data-axonn-element="row"><a data-axonn-element="a">A</a>) <>
           ~s(<b data-axonn-element="b">B</b><i data-axonn-element="c">C</i></div>)

    defp row_edit(seq, identity, property, value, reverses \\ nil),
      do: %{
        seq: seq,
        identity: identity,
        property: property,
        value: value,
        reverses_seq: reverses
      }

    defp row(html) do
      html
      |> LazyHTML.from_document()
      |> LazyHTML.query(~s([data-axonn-element="row"] > *))
      |> Enum.map(&(&1 |> LazyHTML.attribute("data-axonn-element") |> List.first()))
    end

    @tag subject: "LagrangeCanvas.Fold.fold/3/move-lands-at-index-clamped"
    test "a move lands at its index, clamped to the container" do
      for {index, expected} <- [{0, ~w(c a b)}, {1, ~w(a c b)}, {9, ~w(a b c)}, {-3, ~w(c a b)}] do
        move = Jason.encode!(%{to: "row", index: index})
        assert row(Fold.fold(doc(@row), [row_edit(1, "c", "move", move)], @v)) == expected
      end
    end

    @tag subject: "LagrangeCanvas.Fold.fold/3/move-into-own-subtree-skipped"
    test "a move into its own subtree is skipped" do
      move = Jason.encode!(%{to: "a", index: 0})
      assert row(Fold.fold(doc(@row), [row_edit(1, "row", "move", move)], @v)) == ~w(a b c)
    end

    @tag subject: "LagrangeCanvas.Fold.fold/3/duplicates-elements-named-from-seq"
    test "a duplicate's elements are named from its seq, and a later edit reaches them" do
      folded =
        Fold.fold(
          doc(@row),
          [row_edit(4, "b", "duplicate", ""), row_edit(5, "#{@v}:d4.0", "text", "copy")],
          @v
        )

      assert row(folded) == ["a", "b", "#{@v}:d4.0", "c"]
      assert text_of(folded, ~s([data-axonn-element="#{@v}:d4.0"])) == "copy"
      assert text_of(folded, ~s([data-axonn-element="b"])) == "B"
    end

    @tag subject: "LagrangeCanvas.Fold.fold/3/duplicate-keeps-style-element-carried"
    test "a duplicate keeps the style its element carried when it was copied" do
      folded =
        Fold.fold(
          doc(@row),
          [
            row_edit(1, "b", "color", "#ff0000"),
            row_edit(2, "b", "duplicate", ""),
            row_edit(3, "b", "color", "#0000ff")
          ],
          @v
        )

      copy =
        folded
        |> LazyHTML.from_document()
        |> LazyHTML.query(~s([data-axonn-element="#{@v}:d2.0"]))

      assert copy |> LazyHTML.attribute("class") |> List.first("") =~ "ff0000"
    end

    @tag subject: "LagrangeCanvas.Fold.fold/3/rich-content-replaces-children"
    test "rich content replaces the children" do
      folded = Fold.fold(doc(@row), [row_edit(1, "a", "content", "x <strong>y</strong>")], @v)
      assert folded =~ ~s(<a data-axonn-element="a">x <strong>y</strong></a>)
    end

    @tag subject: "LagrangeCanvas.Fold.fold/3/reversed-reversal-restores-edit-reversing"
    test "a reversed reversal restores the edit, and reversing a skipped edit is a no-op" do
      removed = [row_edit(1, "b", "remove", ""), row_edit(2, "b", "reverse", "", 1)]
      assert row(Fold.fold(doc(@row), removed, @v)) == ~w(a b c)

      redone = removed ++ [row_edit(3, "b", "reverse", "", 2)]
      assert row(Fold.fold(doc(@row), redone, @v)) == ~w(a c)

      missing = [row_edit(1, "gone", "text", "x"), row_edit(2, "gone", "reverse", "", 1)]

      assert Fold.fold(doc(@row), missing, @v) == doc(@row)
    end

    @tag subject: "LagrangeCanvas.Fold.fold/3/only-reverse-row-cancels-only"
    test "only a reverse row cancels, and only one naming a seq" do
      not_a_reversal = [row_edit(1, "b", "remove", ""), row_edit(2, "a", "text", "x", 1)]
      assert row(Fold.fold(doc(@row), not_a_reversal, @v)) == ~w(a c)

      unnamed = [row_edit(1, "b", "remove", ""), row_edit(2, "b", "reverse", "", nil)]
      assert row(Fold.fold(doc(@row), unnamed, @v)) == ~w(a c)
    end

    @tag subject: "LagrangeCanvas.Fold.fold/3/edit-naming-no-element-skipped"
    test "an edit naming no element is skipped and the rest still fold" do
      edits = [
        row_edit(1, "gone", "remove", ""),
        row_edit(2, "gone", "move", Jason.encode!(%{to: "row", index: 0})),
        row_edit(3, "c", "remove", "")
      ]

      assert row(Fold.fold(doc(@row), edits, @v)) == ~w(a b)
    end
  end

  defp markup_gen do
    leaf = map(string(:alphanumeric, max_length: 5), & &1)

    tree =
      tree(leaf, fn child ->
        bind(member_of(~w(div span section em strong ul)), fn tag ->
          map(list_of(child, max_length: 3), fn children ->
            "<#{tag}>" <> Enum.join(children) <> "</#{tag}>"
          end)
        end)
      end)

    map(list_of(tree, max_length: 4), &Enum.join/1)
  end

  defp document_gen, do: map(markup_gen(), &doc/1)

  defp edits_gen do
    edit =
      tuple(
        {integer(0..8),
         one_of([
           tuple({constant("text"), string(:alphanumeric, max_length: 4)}),
           tuple({constant("color"), member_of(["red", "blue", ""])}),
           tuple({constant("order"), member_of(["up", "down"])})
         ])}
      )

    map(list_of(edit, max_length: 6), fn edits ->
      edits
      |> Enum.with_index(1)
      |> Enum.map(fn {{n, {property, value}}, seq} -> edit(seq, n, property, value) end)
    end)
  end
end
