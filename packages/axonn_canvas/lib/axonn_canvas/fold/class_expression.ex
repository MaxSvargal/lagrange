defmodule AxonnCanvas.Fold.ClassExpression do
  @moduledoc """
  An earlier style edit (one of `AxonnCanvas.Vocabulary.writes/0`'s ids) as the
  Tailwind class that expresses it exactly, placed in the element's class list
  (`design/FR-314`).

  `:inline` whenever no utility expresses the value, or a class on the element
  of the same utility family cannot be told apart without the theme compiler:
  the edit then folds as an inline style, as it always did.
  """
  @moduledoc tier: :internal

  @sizes ~w(xs sm base lg xl 2xl 3xl 4xl 5xl 6xl 7xl 8xl 9xl)
  @weights ~w(thin extralight light normal medium semibold bold extrabold black)
  @families ~w(sans serif mono)
  @radii ~w(none xs sm md lg xl 2xl 3xl 4xl full)
  @hues ~w(red orange amber yellow lime green emerald teal cyan sky blue indigo violet
           purple fuchsia pink rose slate gray zinc neutral stone)
  @shades ~w(50 100 200 300 400 500 600 700 800 900 950)
  @plain_colors ~w(black white transparent current inherit)
  @text_other ~w(left center right justify start end wrap nowrap balance pretty ellipsis clip)
  @bg_other ~w(fixed local scroll auto cover contain repeat no-repeat repeat-x repeat-y
               repeat-round repeat-space center top bottom left right none)
  @bg_other_prefixes ~w(clip- origin- linear- radial- conic- gradient- blend- top- bottom- left- right-)
  @color_literal ~r/^(#|rgba?\(|hsla?\(|oklch\(|oklab\(|lab\(|lch\(|hwb\(|color\(|color-mix\()/
  @length_literal ~r/^-?[\d.]+[a-z%]*$/
  @reference ~r/^var\(\s*(--[\w-]+)\s*\)$/

  @display %{
    "block" => "block",
    "inline-block" => "inline-block",
    "inline" => "inline",
    "flex" => "flex",
    "inline-flex" => "inline-flex",
    "grid" => "grid",
    "inline-grid" => "inline-grid",
    "contents" => "contents",
    "flow-root" => "flow-root",
    "list-item" => "list-item",
    "table" => "table",
    "none" => "hidden"
  }
  @direction %{
    "row" => "flex-row",
    "column" => "flex-col",
    "row-reverse" => "flex-row-reverse",
    "column-reverse" => "flex-col-reverse"
  }
  @align %{
    "flex-start" => "items-start",
    "flex-end" => "items-end",
    "center" => "items-center",
    "baseline" => "items-baseline",
    "stretch" => "items-stretch"
  }
  @justify %{
    "flex-start" => "justify-start",
    "flex-end" => "justify-end",
    "center" => "justify-center",
    "space-between" => "justify-between",
    "space-around" => "justify-around",
    "space-evenly" => "justify-evenly",
    "stretch" => "justify-stretch",
    "normal" => "justify-normal"
  }
  @keywords %{
    "display" => @display,
    "direction" => @direction,
    "align" => @align,
    "justify" => @justify
  }

  @typedoc "Theme variable names the design declares, without the leading `--`."
  @type theme :: MapSet.t(String.t())

  @doc """
  The class list with `property`'s edit to `value` expressed as a class, or
  `:inline`. `theme` is the set of variables the design's Tailwind theme
  declares (`text-hero`, `color-primary`), which tells its own sizes from its
  own colours.
  """
  @spec express(String.t(), String.t(), String.t(), theme()) :: {:ok, String.t()} | :inline
  def express(property, value, classes, theme) do
    with {:ok, class} <- class_for(property, String.trim(value)),
         {:ok, kept} <- without_owned(property, String.split(classes), theme) do
      {:ok, place(kept, class)}
    end
  end

  defp place({before, [], rest}, class), do: Enum.join(before ++ rest ++ [class], " ")
  defp place({before, [_ | _], rest}, class), do: Enum.join(before ++ [class | rest], " ")

  # ── the class a value is ───────────────────────────────────────────────────

  defp class_for(_property, ""), do: :inline

  defp class_for(property, value) when is_map_key(@keywords, property) do
    case Map.fetch(@keywords[property], value) do
      {:ok, class} -> {:ok, class}
      :error -> :inline
    end
  end

  defp class_for(property, value) do
    cond do
      String.match?(value, ~r/\s|_/) -> :inline
      reference = reference(value) -> variable_class(property, reference)
      String.starts_with?(value, "var(") -> :inline
      true -> literal_class(property, value)
    end
  end

  defp reference(value) do
    case Regex.run(@reference, value, capture: :all_but_first) do
      [name] -> name
      nil -> nil
    end
  end

  @namespaces %{
    "font-size" => {"--text-", "text-", "text-(length:"},
    "color" => {"--color-", "text-", "text-(color:"},
    "background" => {"--color-", "bg-", "bg-("},
    "font-weight" => {"--font-weight-", "font-", "font-(weight:"},
    "radius" => {"--radius-", "rounded-", "rounded-("},
    "padding" => {"--spacing-", "p-", "p-("},
    "margin" => {"--spacing-", "m-", "m-("},
    "gap" => {"--spacing-", "gap-", "gap-("}
  }

  defp variable_class(property, name) do
    {namespace, utility, typed} = Map.fetch!(@namespaces, property)

    case String.split_at(name, String.length(namespace)) do
      {^namespace, key} when key != "" ->
        if String.contains?(key, "--"),
          do: {:ok, typed <> name <> ")"},
          else: {:ok, utility <> key}

      _other ->
        {:ok, typed <> name <> ")"}
    end
  end

  defp literal_class("font-size", value) do
    if String.match?(value, @length_literal),
      do: {:ok, "text-[#{value}]"},
      else: {:ok, "text-[length:#{value}]"}
  end

  defp literal_class("color", value), do: {:ok, color_literal("text", value)}
  defp literal_class("background", value), do: {:ok, color_literal("bg", value)}

  defp literal_class("font-weight", value) do
    if String.match?(value, ~r/^\d+$/), do: {:ok, "font-[#{value}]"}, else: :inline
  end

  defp literal_class("radius", value), do: {:ok, "rounded-[#{value}]"}
  defp literal_class("padding", value), do: {:ok, "p-[#{value}]"}
  defp literal_class("margin", "auto"), do: {:ok, "m-auto"}
  defp literal_class("margin", value), do: {:ok, "m-[#{value}]"}
  defp literal_class("gap", value), do: {:ok, "gap-[#{value}]"}

  defp color_literal(utility, value) do
    if String.match?(value, @color_literal),
      do: "#{utility}-[#{value}]",
      else: "#{utility}-[color:#{value}]"
  end

  # ── the classes the new one replaces ───────────────────────────────────────

  # `{before, owned, after}` around the first owned class, so the new class
  # takes its place; `:inline` when any class is a conflict.
  defp without_owned(property, classes, theme) do
    classes
    |> Enum.reduce_while({[], [], []}, fn class, {before, owned, rest} ->
      case classify(property, class, theme) do
        :conflict -> {:halt, :inline}
        :owned -> {:cont, {before, [class | owned], rest}}
        :unrelated when owned == [] -> {:cont, {[class | before], owned, rest}}
        :unrelated -> {:cont, {before, owned, [class | rest]}}
      end
    end)
    |> case do
      :inline -> :inline
      {before, owned, rest} -> {:ok, {Enum.reverse(before), owned, Enum.reverse(rest)}}
    end
  end

  # A class under a variant or marked important that the edit's utility would
  # own is a conflict: the inline style beat it, and a base class would not.
  defp classify(property, class, theme) do
    {variants?, base} = base(class)

    case {variants?, owns(property, base, theme)} do
      {true, :owned} -> :conflict
      {_variants?, verdict} -> verdict
    end
  end

  defp base(class) do
    [base | variants] = class |> String.split(":") |> Enum.reverse()
    trimmed = base |> String.trim_leading("!") |> String.trim_trailing("!")
    {variants != [] or trimmed != base, trimmed}
  end

  defp owns(property, base, _theme) when is_map_key(@keywords, property) do
    if base in Map.values(@keywords[property]), do: :owned, else: :unrelated
  end

  defp owns("font-size", "text-" <> rest, theme), do: text(rest, theme, :size)
  defp owns("color", "text-" <> rest, theme), do: text(rest, theme, :color)

  defp owns(text_property, _base, _theme) when text_property in ["font-size", "color"],
    do: :unrelated

  defp owns("background", "bg-" <> rest, theme) do
    cond do
      color?(rest, theme) ->
        :owned

      rest in @bg_other or Enum.any?(@bg_other_prefixes, &String.starts_with?(rest, &1)) ->
        :unrelated

      true ->
        :conflict
    end
  end

  defp owns("background", _base, _theme), do: :unrelated

  defp owns("font-weight", "font-" <> rest, theme) do
    cond do
      rest in @weights or MapSet.member?(theme, "font-weight-" <> rest) -> :owned
      String.match?(rest, ~r/^\[(number:)?\d+\]$|^\((weight:)?--[\w-]+\)$/) -> :owned
      rest in @families or MapSet.member?(theme, "font-" <> rest) -> :unrelated
      true -> :conflict
    end
  end

  defp owns("font-weight", _base, _theme), do: :unrelated

  defp owns("radius", "rounded", _theme), do: :owned

  defp owns("radius", "rounded-" <> rest, theme) do
    cond do
      rest in @radii or MapSet.member?(theme, "radius-" <> rest) or arbitrary?(rest) -> :owned
      true -> :conflict
    end
  end

  defp owns("radius", _base, _theme), do: :unrelated
  defp owns("padding", base, theme), do: spacing(base, "p", theme)
  defp owns("margin", "-" <> base, theme), do: spacing(base, "m", theme)
  defp owns("margin", base, theme), do: spacing(base, "m", theme)
  defp owns("gap", base, theme), do: gap(base, theme)

  defp spacing(base, root, theme) do
    case String.split(base, "-", parts: 2) do
      [^root, rest] ->
        if spacing?(rest, theme) or (root == "m" and rest == "auto"),
          do: :owned,
          else: :conflict

      [side, _rest] ->
        if String.starts_with?(side, root) and String.length(side) == 2,
          do: :conflict,
          else: :unrelated

      _other ->
        :unrelated
    end
  end

  defp gap("gap-x-" <> _rest, _theme), do: :conflict
  defp gap("gap-y-" <> _rest, _theme), do: :conflict
  defp gap("gap-" <> rest, theme), do: if(spacing?(rest, theme), do: :owned, else: :conflict)
  defp gap(_base, _theme), do: :unrelated

  defp spacing?(rest, theme),
    do:
      String.match?(rest, ~r/^\d+(\.\d+)?$|^px$/) or arbitrary?(rest) or
        MapSet.member?(theme, "spacing-" <> rest)

  defp text(rest, theme, wanted) do
    size? = size?(rest, theme)
    color? = color?(rest, theme)

    cond do
      size? and color? -> :conflict
      size? -> if wanted == :size, do: :owned, else: :unrelated
      color? -> if wanted == :color, do: :owned, else: :unrelated
      rest in @text_other -> :unrelated
      true -> :conflict
    end
  end

  defp size?(rest, theme) do
    rest in @sizes or MapSet.member?(theme, "text-" <> rest) or
      String.match?(rest, ~r/^\[(length:[^\]]+|-?[\d.]+[a-z%]*|(clamp|calc|min|max)\(.*)\]$/) or
      String.match?(rest, ~r/^\(length:--[\w-]+\)$/)
  end

  defp color?(rest, theme) do
    name = rest |> String.split("/") |> hd()

    name in @plain_colors or palette?(name) or MapSet.member?(theme, "color-" <> name) or
      String.match?(name, ~r/^\[color:[^\]]+\]$|^\(color:--[\w-]+\)$/) or
      (String.match?(name, ~r/^\[.*\]$/) and
         String.match?(String.slice(name, 1..-2//1), @color_literal))
  end

  defp palette?(name) do
    case String.split(name, "-") do
      [hue, shade] -> hue in @hues and shade in @shades
      _other -> false
    end
  end

  defp arbitrary?(rest), do: String.match?(rest, ~r/^\[[^\]]+\]$|^\(--[\w-]+\)$/)
end
