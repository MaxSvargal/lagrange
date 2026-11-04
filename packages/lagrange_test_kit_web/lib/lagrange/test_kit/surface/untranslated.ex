if Mix.env() == :test do
  defmodule LagrangeWeb.Surface.Test.Untranslated do
    @moduledoc """
    The English left in a page rendered in another locale:
    every visible text run, and every `aria-label`, `title`, `placeholder` and
    `alt`, that holds a Latin word of three letters or more outside code,
    URLs, paths, identifiers and the allowed names, the product's among them.
    """
    @moduledoc tier: :public

    @code_tags ~w(code pre kbd samp script style template svg)
    @read_attributes ~w(aria-label title placeholder alt)
    @allowed ~w(API UTC URL HTML CSS JSON Tailwind Esc Cmd Ctrl)
    @noise ~r{https?://\S+|\S+@\S+\.\S+|@\w+|\S*[/\\]\S*|%\{\w+\}|\S*[_.:]\w\S*}u
    @word ~r/(?<![\p{L}\p{N}])[A-Za-z]{3,}(?![\p{L}\p{N}])/u

    @typedoc "One text run that reads as English, and the words that made it so."
    @type finding :: %{text: String.t(), words: [String.t()]}

    @doc """
    The text runs of `html` that hold English words. `allow:` adds words to
    the allowed names.
    """
    @spec english(String.t(), keyword()) :: [finding()]
    def english(html, opts \\ []) when is_binary(html) do
      allowed = MapSet.new(product_names() ++ @allowed ++ Keyword.get(opts, :allow, []))

      html
      |> LazyHTML.from_fragment()
      |> LazyHTML.to_tree()
      |> runs([])
      |> Enum.reverse()
      |> Enum.flat_map(&finding(&1, allowed))
      |> Enum.uniq()
    end

    defp product_names do
      if Code.ensure_loaded?(Lagrange.Platform.Config),
        do: [Lagrange.Platform.Config.product_name()],
        else: []
    end

    defp runs(nodes, acc) when is_list(nodes), do: Enum.reduce(nodes, acc, &run/2)

    defp run(text, acc) when is_binary(text), do: [text | acc]
    defp run({:comment, _text}, acc), do: acc
    defp run({tag, _attributes, _children}, acc) when tag in @code_tags, do: acc

    defp run({_tag, attributes, children}, acc) do
      read = for {name, value} <- attributes, name in @read_attributes, do: value
      runs(children, Enum.reverse(read, acc))
    end

    defp finding(text, allowed) do
      text = text |> String.replace(~r/\s+/u, " ") |> String.trim()

      words =
        @noise
        |> Regex.replace(text, " ")
        |> then(&Regex.scan(@word, &1))
        |> List.flatten()
        |> Enum.reject(&MapSet.member?(allowed, &1))

      if words == [], do: [], else: [%{text: text, words: words}]
    end
  end
end
