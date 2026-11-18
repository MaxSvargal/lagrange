defmodule Gatehouse.Kit do
  @moduledoc """
  A product's UI kit read from source, uncompiled (`verification/FR-1340`,
  `FR-1341`): each module under `kit: [paths:]` in `.gatehouse.exs` that
  defines a function component, with its components and its purpose, the
  first paragraph of its `@moduledoc`. A module whose `@moduledoc` is
  `false` is not listed. As a check, a kit module that states no purpose
  is a finding.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding

  @type part :: %{
          module: String.t(),
          file: String.t(),
          line: pos_integer(),
          components: [String.t()],
          purpose: String.t()
        }

  @doc "The kit modules under `root`'s `kit: [paths:]`, by file."
  @spec parts(Path.t()) :: [part()]
  def parts(root) do
    case List.wrap(Gatehouse.Config.section(:kit, root)[:paths]) do
      [] ->
        []

      globs ->
        for rel <- Gatehouse.SourceRules.listed(root, globs),
            part = read(rel, File.read!(Path.join(root, rel))),
            part != nil,
            do: part
    end
  end

  @doc "The catalogue `mix gatehouse.kit` prints: a module, its `<.components>`, its purpose."
  def catalogue(parts) do
    parts
    |> Enum.sort_by(& &1.module)
    |> Enum.map_join("\n", fn part ->
      tags = Enum.map_join(part.components, " ", &"<.#{&1}>")
      "#{part.module}\n  #{tags}\n  #{part.purpose}"
    end)
  end

  @impl true
  def findings(root) do
    for %{purpose: ""} = part <- parts(root) do
      %Finding{
        rule: "kit",
        file: part.file,
        line: part.line,
        message:
          "#{part.module} draws #{length(part.components)} components and states no purpose; " <>
            "open its @moduledoc with a paragraph saying what it draws"
      }
    end
  end

  defp read(rel, text) do
    with {:ok, ast} <- Code.string_to_quoted(text),
         {:defmodule, meta, [{:__aliases__, _, names}, [do: body]]} <- first_module(ast),
         [_ | _] = components <- components(body),
         purpose when is_binary(purpose) <- purpose(body) do
      %{
        module: Enum.map_join(names, ".", &Atom.to_string/1),
        file: rel,
        line: meta[:line],
        components: components,
        purpose: purpose
      }
    else
      _ -> nil
    end
  end

  defp first_module({:defmodule, _, _} = node), do: node
  defp first_module({:__block__, _, nodes}), do: Enum.find(nodes, &match?({:defmodule, _, _}, &1))
  defp first_module(_ast), do: nil

  defp forms({:__block__, _, forms}), do: forms
  defp forms(form), do: [form]

  defp components(body) do
    body
    |> forms()
    |> Enum.flat_map(fn
      {:def, _, [{name, _, [{:assigns, _, context}]} | _]} when is_atom(context) ->
        [Atom.to_string(name)]

      _form ->
        []
    end)
    |> Enum.uniq()
  end

  defp purpose(body) do
    body
    |> forms()
    |> Enum.find_value("", fn
      {:@, _, [{:moduledoc, _, [false]}]} -> :hidden
      {:@, _, [{:moduledoc, _, [doc]}]} -> doc |> text() |> first_paragraph()
      _form -> nil
    end)
  end

  defp text(doc) when is_binary(doc), do: doc
  defp text({sigil, _, [{:<<>>, _, [doc]}, _]}) when sigil in [:sigil_S, :sigil_s], do: doc
  defp text(_doc), do: nil

  defp first_paragraph(nil), do: nil

  defp first_paragraph(doc) do
    doc
    |> String.trim()
    |> String.split(~r/\n\s*\n/, parts: 2)
    |> hd()
    |> String.split()
    |> Enum.join(" ")
  end
end
