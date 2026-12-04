defmodule Gatehouse.Graph.References do
  @moduledoc """
  The module names a source file writes under a namespace, or a list of them, read off the
  AST so docs, comments and strings never count (`verification/FR-067`),
  and the modules a file defines.
  """
  @moduledoc tier: :public

  alias Gatehouse.SourceCache

  @doc """
  Every module name under `namespace` written in `path`, in source order, as
  tagged name parts:

    * `{:alias, parts}` -- an alias starting with `namespace`;
    * `{:multi, base, suffixes}` -- `alias Namespace.X.{A, B.C}`;
    * `{:concat, parts, complete?}` -- `Module.concat/1,2` or `Module.safe_concat/1,2` over a
      list, `~w` or two parts, with its literal leading parts, a dotted string read as the name
      it spells, and whether every part was literal;
    * `{:atom, parts}` -- an `:"Elixir.Namespace..."` atom;
    * `{:via, parts}` -- `A.B` where `A` is a local alias of a `namespace` module.
  """
  def walk(path, namespaces) when is_list(namespaces) do
    heads = Enum.map(namespaces, &head/1)

    # ⚠️ One read and one parse for every namespace: a repository-wide check walks each file
    # under every top namespace the repository defines.
    SourceCache.fetch(__MODULE__, {:walk, heads}, path, fn source ->
      ast = Code.string_to_quoted!(source)
      Enum.flat_map(heads, &walk_ast(ast, &1))
    end)
  end

  def walk(path, namespace) do
    namespace = head(namespace)
    SourceCache.fetch(__MODULE__, {:walk, namespace}, path, &walk_source(&1, namespace))
  end

  @doc "The full module name of every `walk/2` item, as `Module.concat/1` gives it."
  def full_names(items, _namespace), do: Enum.flat_map(items, &full_name/1)

  defp full_name({:alias, parts}), do: [Module.concat(parts)]
  defp full_name({:via, parts}), do: [Module.concat(parts)]
  defp full_name({:atom, parts}), do: [Module.concat(parts)]
  defp full_name({:concat, parts, true}), do: [Module.concat(parts)]
  defp full_name({:concat, _parts, false}), do: []
  defp full_name({:multi, base, suffixes}), do: Enum.map(suffixes, &Module.concat(base ++ &1))

  @doc "The segment after `namespace`, or any of a list of them, of every `walk/2` item that has one."
  def segments(items, namespaces) when is_list(namespaces),
    do: Enum.flat_map(items, fn item -> Enum.flat_map(namespaces, &segment(item, head(&1))) end)

  def segments(items, namespace), do: Enum.flat_map(items, &segment(&1, head(namespace)))

  defp head(namespace) do
    case Atom.to_string(namespace) do
      "Elixir." <> name -> String.to_atom(name)
      _ -> namespace
    end
  end

  defp segment({:alias, [namespace, segment | _]}, namespace), do: [segment]
  defp segment({:multi, [namespace, segment | _], _suffixes}, namespace), do: [segment]
  defp segment({:concat, [namespace, segment | _], _complete?}, namespace), do: [segment]
  defp segment({:atom, [namespace, segment | _]}, namespace), do: [segment]
  defp segment(_item, _namespace), do: []

  defp walk_source(source, namespace),
    do: source |> Code.string_to_quoted!() |> walk_ast(namespace)

  defp walk_ast(ast, namespace) do
    aliases = local_aliases(ast, namespace)

    {_ast, found} =
      Macro.prewalk(ast, [], fn
        {{:., _, [{:__aliases__, _, [^namespace | _] = base}, :{}]}, _, suffixes}, acc ->
          {nil, [{:multi, base, Enum.flat_map(suffixes, &alias_parts/1)} | acc]}

        {:__aliases__, _meta, [^namespace, segment | _] = parts} = node, acc
        when is_atom(segment) ->
          {node, [{:alias, parts} | acc]}

        {:__aliases__, _meta, [head, next | rest]} = node, acc
        when is_atom(head) and is_atom(next) and is_map_key(aliases, head) ->
          {node, [{:via, Map.fetch!(aliases, head) ++ [next | rest]} | acc]}

        {{:., _, [{:__aliases__, _, [:Module]}, concat]}, _, [parts]} = node, acc
        when concat in [:concat, :safe_concat] ->
          {node, concat_item(parts, namespace) ++ acc}

        {{:., _, [{:__aliases__, _, [:Module]}, concat]}, _, [left, right]} = node, acc
        when concat in [:concat, :safe_concat] ->
          {node, concat_item([left, right], namespace) ++ acc}

        atom, acc when is_atom(atom) and not is_nil(atom) and not is_boolean(atom) ->
          {atom, elixir_atom_item(atom, namespace) ++ acc}

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(found)
  end

  defp alias_parts({:__aliases__, _, parts}) when is_list(parts), do: [parts]
  defp alias_parts(_), do: []

  defp local_aliases(ast, namespace) do
    {_ast, aliases} =
      Macro.prewalk(ast, %{}, fn
        {:alias, _, [{:__aliases__, _, [^namespace | _] = parts}]} = node, acc ->
          {node, Map.put(acc, List.last(parts), parts)}

        {:alias, _,
         [{:__aliases__, _, [^namespace | _] = parts}, [as: {:__aliases__, _, [name]}]]} =
            node,
        acc ->
          {node, Map.put(acc, name, parts)}

        {:alias, _, [{{:., _, [{:__aliases__, _, [^namespace | _] = base}, :{}]}, _, suffixes}]} =
            node,
        acc ->
          {node,
           suffixes
           |> Enum.flat_map(&alias_parts/1)
           |> Enum.reduce(acc, &Map.put(&2, List.last(&1), base ++ &1))}

        node, acc ->
          {node, acc}
      end)

    Map.delete(aliases, namespace)
  end

  defp concat_item({:sigil_w, _, [{:<<>>, _, [words]}, _]}, namespace) when is_binary(words),
    do: words |> String.split() |> concat_item(namespace)

  defp concat_item(parts, namespace) when is_list(parts) do
    {literal, rest} = Enum.split_while(parts, &literal_part?/1)
    names = Enum.flat_map(literal, &part_names/1)

    case names do
      [^namespace, segment | _] when is_atom(segment) -> [{:concat, names, rest == []}]
      _ -> []
    end
  end

  defp concat_item(_parts, _namespace), do: []

  defp literal_part?({:__aliases__, _, names}), do: Enum.all?(names, &is_atom/1)
  defp literal_part?(part), do: is_atom(part) or is_binary(part)

  defp part_names({:__aliases__, _, names}), do: names
  defp part_names(part) when is_binary(part), do: part |> String.split(".") |> atoms()
  defp part_names(atom), do: [atom]

  defp atoms(names), do: Enum.map(names, &String.to_atom/1)

  defp elixir_atom_item(atom, namespace) do
    prefix = "Elixir.#{namespace}."

    case Atom.to_string(atom) do
      ^prefix <> rest ->
        [{:atom, [namespace | rest |> String.split(".") |> Enum.map(&String.to_atom/1)]}]

      _ ->
        []
    end
  end

  @doc "The modules `path` defines with `defmodule` or `defprotocol`, nested ones included."
  def defined(path) do
    SourceCache.fetch(
      __MODULE__,
      :defined,
      path,
      &(&1 |> Code.string_to_quoted!() |> defined([]))
    )
  end

  defp defined({definer, _, [{:__aliases__, _, parts}, [do: body]]}, prefix)
       when definer in [:defmodule, :defprotocol] and is_list(parts) do
    if Enum.all?(parts, &is_atom/1) do
      name = prefix ++ parts
      [Module.concat(name) | defined(body, name)]
    else
      defined(body, prefix)
    end
  end

  defp defined({left, _, right}, prefix), do: defined(left, prefix) ++ defined(right, prefix)
  defp defined({left, right}, prefix), do: defined(left, prefix) ++ defined(right, prefix)
  defp defined(list, prefix) when is_list(list), do: Enum.flat_map(list, &defined(&1, prefix))
  defp defined(_leaf, _prefix), do: []

  @doc """
  The tier of each module `path` defines outside a `quote` (`platform/FR-060`):
  `:internal` for `@moduledoc false` or `tier: :internal`, `:extension` for
  `tier: :extension`, `:public` for a text moduledoc with `tier: :public`,
  `:untagged` for one without a tier, which a product may not name (`platform/FR-088`),
  `:undocumented` for none.
  """
  def tiers(path), do: Map.new(moduledocs(path), fn {module, {tier, _, _}} -> {module, tier} end)

  @doc "The `facade:` each module of `path` names beside its tier, as an alias or a string: the module to use instead."
  def facades(path),
    do: for({module, {_, facade, _}} <- moduledocs(path), facade, into: %{}, do: {module, facade})

  @doc false
  def untagged(path), do: for({module, {_, _, false}} <- moduledocs(path), do: module)

  @doc """
  The extension points (`platform/FR-265`) the compiled `beam` declares: each
  callback, function or macro whose `@doc` carries `extension_point:`, as a map
  of `module`, `module_tier`, `kind`, `name`, `arity` and `declaration`. A
  function reading several settings or manifest keys carries a list of
  declarations, each naming its `key`, and gives one point per key.
  """
  @spec extension_points(Path.t()) :: [map()]
  def extension_points(beam) do
    case docs(beam) do
      {:docs_v1, _, _, _, moduledoc, module_meta, docs} ->
        module = beam |> Path.basename(".beam") |> String.to_atom()

        for {{kind, name, arity}, _, _, _, %{extension_point: declared}} <- docs,
            declaration <- declarations(declared) do
          %{
            module: module,
            module_tier: beam_tier(moduledoc, module_meta),
            kind: kind,
            name: name,
            arity: arity,
            declaration: declaration
          }
        end

      _ ->
        []
    end
  end

  defp docs(beam) do
    with {:ok, binary} <- File.read(beam),
         {:ok, {_module, [{~c"Docs", chunk}]}} <- :beam_lib.chunks(binary, [~c"Docs"]) do
      :erlang.binary_to_term(chunk)
    else
      _ -> nil
    end
  end

  defp declarations([first | _] = list) when is_list(first) or is_map(first), do: list
  defp declarations(declaration), do: [declaration]

  defp beam_tier(:hidden, _meta), do: :internal
  defp beam_tier(_doc, %{tier: tier}) when tier in [:internal, :extension, :public], do: tier
  defp beam_tier(_doc, _meta), do: :untagged

  defp moduledocs(path) do
    SourceCache.fetch(
      __MODULE__,
      :moduledocs,
      path,
      &(&1 |> Code.string_to_quoted!() |> tiers([]))
    )
  end

  defp tiers({:quote, _, _}, _prefix), do: %{}

  defp tiers({definer, _, [{:__aliases__, _, parts}, [do: body]]}, prefix)
       when definer in [:defmodule, :defprotocol] and is_list(parts) do
    if Enum.all?(parts, &is_atom/1) do
      name = prefix ++ parts
      Map.put(tiers(body, name), Module.concat(name), tier(statements(body)))
    else
      tiers(body, prefix)
    end
  end

  defp tiers({left, _, right}, prefix), do: Map.merge(tiers(left, prefix), tiers(right, prefix))
  defp tiers({left, right}, prefix), do: Map.merge(tiers(left, prefix), tiers(right, prefix))

  defp tiers(list, prefix) when is_list(list),
    do: list |> Enum.map(&tiers(&1, prefix)) |> Enum.reduce(%{}, &Map.merge(&2, &1))

  defp tiers(_leaf, _prefix), do: %{}

  defp tier(statements) do
    docs = for {:@, _, [{:moduledoc, _, [doc]}]} <- statements, do: doc
    meta = Enum.find(docs, [], &Keyword.keyword?/1)

    tier =
      cond do
        false in docs -> :internal
        meta[:tier] in [:internal, :extension] -> meta[:tier]
        Enum.all?(docs, &Keyword.keyword?/1) -> :undocumented
        meta[:tier] == :public -> :public
        true -> :untagged
      end

    {tier, alias_name(meta[:facade]), false in docs or meta[:tier] != nil}
  end

  defp alias_name({:__aliases__, _, parts}), do: Module.concat(parts)
  defp alias_name(name) when is_binary(name), do: Module.concat([name])
  defp alias_name(nil), do: nil

  defp statements({:__block__, _, list}), do: list
  defp statements(single), do: [single]
end
