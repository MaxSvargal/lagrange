defmodule LagrangeCanvas.VocabularyTest do
  # guards: design/FR-314, what a class, style or theme edit may record
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias LagrangeCanvas.Vocabulary

  describe "class" do
    @tag subject: "LagrangeCanvas.Vocabulary.check/2/list-inside-design-recordable-stands"
    test "a list inside the design is recordable as it stands" do
      assert :ok = Vocabulary.check("class", "mt-2 text-[17px] md:p-6 bg-(--brand)")
      assert Vocabulary.reduce("class", "  mt-2   text-xl ") == "  mt-2   text-xl "
    end

    @tag subject: "LagrangeCanvas.Vocabulary.reduce/2/class-reaching-outside-dropped-rest"
    test "a class reaching outside is dropped and the rest kept" do
      assert Vocabulary.reduce("class", "a bg-[url(x.png)] b") == "a b"
      assert {:error, _} = Vocabulary.check("class", "a bg-[url(x.png)] b")
    end

    @tag subject: "LagrangeCanvas.Vocabulary"
    property "the reduced list is the input minus exactly the offending classes, in order" do
      check all(
              classes <-
                list_of(
                  one_of([
                    member_of(~w|p-2 text-xl font-bold md:p-6 text-[17px] bg-(--x)|),
                    member_of(~w|bg-[url(a)] x-[//evil] y-[a;b] z-[@import]|)
                  ])
                )
            ) do
        inside = Enum.filter(classes, &Vocabulary.admissible?/1)
        assert String.split(Vocabulary.reduce("class", Enum.join(classes, " "))) == inside
      end
    end
  end

  describe "style" do
    @tag subject: "LagrangeCanvas.Vocabulary.reduce/2/declaration-reaching-outside-dropped-rest"
    test "a declaration reaching outside is dropped and the rest kept" do
      assert Vocabulary.reduce("style", "color: red; background: url(x.png); margin: 0") ==
               "color: red; margin: 0"
    end

    @tag subject: "LagrangeCanvas.Vocabulary.check/2/style-inside-design-recordable-stands"
    test "a style inside the design is recordable as it stands" do
      assert :ok = Vocabulary.check("style", "color: red; margin: 0;")
    end
  end

  describe "token" do
    @tag subject: "LagrangeCanvas.Vocabulary.token/1"
    test "one variable and a value inside the design" do
      assert {:ok, "--color-primary", "#0a7"} = Vocabulary.token("--color-primary: #0a7")
      assert :ok = Vocabulary.check("token", "--text-hero: 4rem")
    end

    @tag subject: "LagrangeCanvas.Vocabulary.check/2/anything-else-refused-whole"
    test "anything else is refused whole" do
      assert {:error, _} = Vocabulary.check("token", "--color-primary: url(https://x.test)")
      assert {:error, _} = Vocabulary.check("token", "color: red")
      assert {:error, _} = Vocabulary.check("token", "--color-primary:")
      assert {:error, _} = Vocabulary.check("token", "--a: b; --c: d")
    end
  end

  describe "structure" do
    @tag subject: "LagrangeCanvas.Vocabulary.check/2/move-names-parent-index"
    test "a move names a parent and an index" do
      assert :ok = Vocabulary.check("move", ~s({"to":"main","index":-1}))
      assert {:ok, "main", 2} = Vocabulary.move(~s({"to":"main","index":2}))

      for value <- [
            "",
            "main",
            ~s({"to":"","index":0}),
            ~s({"to":"main"}),
            ~s({"to":"m","index":"1"})
          ] do
        assert {:error, _} = Vocabulary.check("move", value), inspect(value)
      end
    end

    @tag subject: "LagrangeCanvas.Vocabulary.reduce/2/removal-duplicate-record-no-value"
    test "a removal and a duplicate record no value" do
      assert Vocabulary.reduce("remove", "anything") == ""
      assert :ok = Vocabulary.check("duplicate", "")
    end
  end

  describe "content (studio/FR-310)" do
    @allowed ~w(strong em u s code a br)

    @tag subject: "LagrangeCanvas.Vocabulary.reduce/2/allowlist-stands-everything-else-arrives"
    test "the allowlist stands and everything else arrives as its text" do
      assert Vocabulary.reduce("content", "Make <strong>this</strong> bold") ==
               "Make <strong>this</strong> bold"

      assert Vocabulary.reduce(
               "content",
               ~s(<h1>Big</h1><img src="x.png"><span style="color:red">red</span> <b>strong</b>)
             ) == "Bigred <strong>strong</strong>"

      assert Vocabulary.reduce(
               "content",
               ~s|<a href="javascript:x()" class="k">go</a><a href="/t" id="q">t</a>|
             ) ==
               ~s|go<a href="/t">t</a>|

      assert Vocabulary.reduce("content", "x<br>y<script>bad()</script>") == "x<br>y"

      assert Vocabulary.reduce(
               "content",
               ~s|<a href="java&#9;script:x()">a</a><a href="&#1;javascript:x()">b</a>|
             ) == "ab"
    end

    @tag subject: "LagrangeCanvas.Vocabulary.reduce/2/recorded-value-holds-only-allowlisted"
    property "the recorded value holds only allowlisted tags and every text node, in order" do
      check all(fragment <- fragment_gen()) do
        reduced = Vocabulary.reduce("content", fragment)
        tree = LazyHTML.from_fragment(reduced)

        for element <- LazyHTML.query(tree, "*") do
          [{name, attrs, _children}] = LazyHTML.to_tree(element)
          assert name in @allowed, "#{name} survived in #{inspect(reduced)}"
          assert Enum.all?(attrs, &match?({"href", _}, &1)) and (attrs == [] or name == "a")
        end

        assert LazyHTML.text(tree) == fragment |> LazyHTML.from_fragment() |> LazyHTML.text()
        assert Vocabulary.reduce("content", reduced) == reduced
      end
    end

    defp fragment_gen do
      tree =
        tree(text_gen(), fn child ->
          gen all(
                tag <- member_of(~w(strong b em i u s del code a span div h1 p section)),
                attrs <-
                  member_of([
                    "",
                    ~s( style="color:red"),
                    ~s( href="/x"),
                    ~s( href="javascript:y"),
                    ~s( class="k")
                  ]),
                children <- list_of(child, max_length: 3)
              ) do
            "<#{tag}#{attrs}>#{Enum.join(children)}</#{tag}>"
          end
        end)

      gen all(
            parts <-
              list_of(one_of([tree, constant("<br>"), constant(~s(<img src="z.png">))]),
                max_length: 4
              )
          ) do
        Enum.join(parts)
      end
    end

    defp text_gen, do: string([?a..?z, ?\s], max_length: 5)
  end
end
