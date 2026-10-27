defmodule LagrangeCanvas.Fold.ClassExpressionTest do
  # guards: design/FR-314, an earlier style edit folds as a class
  use ExUnit.Case, async: true

  alias LagrangeCanvas.Fold.ClassExpression

  @theme MapSet.new(~w(text-hero color-primary spacing-gutter radius-card font-weight-heavy))

  defp express(property, value, classes, theme \\ @theme),
    do: ClassExpression.express(property, value, classes, theme)

  describe "a value becomes the class that expresses it" do
    @tag subject: "LagrangeCanvas.Fold.ClassExpression/theme-variable-becomes-utility-reads"
    test "a theme variable becomes the utility that reads it" do
      assert {:ok, "text-hero font-bold"} =
               express("font-size", "var(--text-hero)", "text-lg font-bold")

      assert {:ok, "bg-primary"} = express("background", "var(--color-primary)", "")
      assert {:ok, "text-primary"} = express("color", "var(--color-primary)", "")
      assert {:ok, "p-gutter"} = express("padding", "var(--spacing-gutter)", "p-2")
      assert {:ok, "rounded-card"} = express("radius", "var(--radius-card)", "rounded-lg")
      assert {:ok, "font-heavy"} = express("font-weight", "var(--font-weight-heavy)", "font-bold")
    end

    @tag subject: "LagrangeCanvas.Fold.ClassExpression/any-other-variable-becomes-typed"
    test "any other variable becomes a typed variable class" do
      assert {:ok, "bg-(--ax-edit-color-1)"} = express("background", "var(--ax-edit-color-1)", "")

      assert {:ok, "text-(length:--ax-edit-size-1)"} =
               express("font-size", "var(--ax-edit-size-1)", "")

      assert {:ok, "text-(color:--brand)"} = express("color", "var(--brand)", "")
    end

    @tag subject: "LagrangeCanvas.Fold.ClassExpression/keyword-becomes-keyword-utility-replaced"
    test "a keyword becomes its keyword utility, in the replaced class's place" do
      assert {:ok, "mt-2 flex text-sm"} = express("display", "flex", "mt-2 block text-sm")
      assert {:ok, "hidden"} = express("display", "none", "")
      assert {:ok, "flex items-center"} = express("align", "center", "flex items-start")
      assert {:ok, "justify-between"} = express("justify", "space-between", "")
      assert {:ok, "flex-col"} = express("direction", "column", "flex-row")
    end

    @tag subject: "LagrangeCanvas.Fold.ClassExpression/literal-becomes-arbitrary-value"
    test "a literal becomes an arbitrary value" do
      assert {:ok, "p-[12px]"} = express("padding", "12px", "")
      assert {:ok, "text-[17px]"} = express("font-size", "17px", "text-lg")
      assert {:ok, "text-[#ff0066]"} = express("color", "#ff0066", "text-red-500")
      assert {:ok, "bg-[color:red]"} = express("background", "red", "")
      assert {:ok, "m-auto"} = express("margin", "auto", "m-4")
      assert {:ok, "font-[700]"} = express("font-weight", "700", "")
    end

    @tag subject: "LagrangeCanvas.Fold.ClassExpression/classes-other-utilities-stay-order"
    test "classes of other utilities stay, in order" do
      assert {:ok, "mt-2 text-xl font-bold text-primary"} =
               express("font-size", "var(--text-xl)", "mt-2 text-lg font-bold text-primary")
    end
  end

  describe "an edit stays inline" do
    @tag subject: "LagrangeCanvas.Fold.ClassExpression/when-no-utility-expresses-value"
    test "when no utility expresses the value" do
      assert :inline = express("margin", "calc(1rem + 3%)", "")
      assert :inline = express("padding", "4px 8px", "")
      assert :inline = express("display", "inline-table", "")
      assert :inline = express("font-weight", "bolder", "")
      assert :inline = express("padding", "", "p-2")
    end

    @tag subject: "LagrangeCanvas.Fold.ClassExpression/when-class-ambiguous-without-theme"
    test "when a class is ambiguous without the theme compiler" do
      both = MapSet.new(~w(text-primary color-primary))
      assert :inline = express("font-size", "17px", "text-primary", both)
      assert :inline = express("font-size", "17px", "text-brandish")
      assert :inline = express("background", "red", "bg-hero-pattern")
    end

    @tag subject: "LagrangeCanvas.Fold.ClassExpression/when-class-same-family-would"
    test "when a class of the same family would still win" do
      assert :inline = express("padding", "8px", "px-4")
      assert :inline = express("margin", "8px", "-mt-2")
      assert :inline = express("radius", "4px", "rounded-t-lg")
      assert :inline = express("gap", "4px", "gap-x-2")
      assert :inline = express("padding", "8px", "md:p-4")
      assert :inline = express("padding", "8px", "!p-4")
    end

    @tag subject: "LagrangeCanvas.Fold.ClassExpression/class-under-variant-another-utility"
    test "a class under a variant of another utility is left alone" do
      assert {:ok, "md:text-lg p-[8px]"} = express("padding", "8px", "md:text-lg")
    end
  end
end
