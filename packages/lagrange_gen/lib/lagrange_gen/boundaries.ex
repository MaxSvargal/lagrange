defmodule LagrangeGen.Boundaries do
  @moduledoc """
  The boundary of a generated application's Ash domain
  (`verification/FR-1252`): `use Boundary` with the resources its code
  interface admits, those with a `define`, as its exports. A resource with
  none is called through the domain. What a person added to the line stays.
  """
  @moduledoc tier: :internal

  @interface ["define", "define_calculation"]

  @doc """
  `source`, a domain's file, with its boundary: a new line before
  `use Ash.Domain`, or the exports of the line it has. A source that is no
  domain, or whose boundary lists no exports, stays as it is.
  """
  @spec declare(String.t()) :: String.t()
  def declare(source) do
    # ⚠️ Names stay strings: they come from a recipe, and an atom is never freed.
    with {:ok, {"defmodule", _, [{:__aliases__, _, domain}, [do: body]]}} <-
           Code.string_to_quoted(source, static_atoms_encoder: &encode_name/2),
         statements = statements(body),
         true <-
           Enum.any?(
             statements,
             &match?({"use", _, [{:__aliases__, _, ["Ash", "Domain"]} | _]}, &1)
           ) do
      exports = exports(statements, domain)

      if Enum.any?(statements, &match?({"use", _, [{:__aliases__, _, ["Boundary"]} | _]}, &1)),
        do: widen(source, exports),
        else: add(source, exports)
    else
      _other -> source
    end
  end

  if Code.ensure_loaded?(Igniter) do
    @doc "The boundary of `domain` in `igniter`, after its code interface changed."
    @spec ensure(Igniter.t(), module()) :: Igniter.t()
    def ensure(igniter, domain) do
      path = LagrangeGen.module_path(igniter, domain)

      if Igniter.exists?(igniter, path) do
        igniter
        |> Igniter.include_existing_file(path)
        |> Igniter.update_file(
          path,
          &Rewrite.Source.update(&1, :content, fn text -> declare(text) end)
        )
      else
        igniter
      end
    end
  end

  defp encode_name("do", _meta), do: {:ok, :do}
  defp encode_name(name, _meta), do: {:ok, name}

  defp statements({:__block__, _, statements}), do: statements
  defp statements(statement), do: [statement]

  defp exports(statements, domain) do
    for {"resources", _, [[do: block]]} <- statements,
        {"resource", _, [{:__aliases__, _, name}, [do: interface]]} <- statements(block),
        Enum.any?(statements(interface), &match?({call, _, _} when call in @interface, &1)),
        List.starts_with?(name, domain),
        uniq: true,
        do: name |> Enum.drop(length(domain)) |> Enum.join(".")
  end

  defp add(source, exports) do
    line = "  use Boundary, top_level?: true, exports: [#{Enum.join(exports, ", ")}]\n"
    String.replace(source, ~r/^  use Ash\.Domain\b/m, line <> "  use Ash.Domain", global: false)
  end

  defp widen(source, exports) do
    Regex.replace(
      ~r/(^  use Boundary,(?:(?!^  use ).)*?exports: \[)([^\]]*)\]/ms,
      source,
      fn _line, head, held ->
        held = held |> String.split(",", trim: true) |> Enum.map(&String.trim/1)
        head <> Enum.join(Enum.uniq(held ++ exports), ", ") <> "]"
      end,
      global: false
    )
  end
end
