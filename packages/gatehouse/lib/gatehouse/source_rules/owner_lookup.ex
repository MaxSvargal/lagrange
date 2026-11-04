defmodule Gatehouse.SourceRules.OwnerLookup do
  @moduledoc """
  The test owner is looked up in one place, compiled for `:test` only
  (`testing/FR-029`). `source_rules:` in `.gatehouse.exs` names the `lib:`
  globs scanned, the `seams:` file whose `owner_lookup_confined` row permits
  a walk of `$callers`, and `owner: [module:, file:, key:]`: the lookup's
  module and file and the key a carrier puts the owner under; without
  `owner:` the rules check nothing.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules

  @impl true
  def rules, do: rules(config())

  @doc "The rules over the `source_rules:` section `config`."
  def rules(config) do
    case config[:owner] do
      nil ->
        []

      owner ->
        lib = Keyword.get(config, :lib, [])

        [
          only_in(
            "owner_lookup_confined",
            lib,
            text([~s(:"$callers"), ~s(:"$ancestors")]),
            seam(config, "owner_lookup_confined"),
            "walks $callers or $ancestors; read the test owner through #{inspect(owner[:module])}.lookup/0"
          ),
          rule("owner_lookup_test_only", &test_only(&1, lib, owner))
        ]
    end
  end

  defp test_only(root, lib, owner) do
    file = owner[:file]
    name = owner[:module] |> Module.split() |> List.last()

    case File.read(Path.join(root, file)) do
      {:ok, source} ->
        {prod, test} = branches(source)

        own =
          [
            test == [] && "the owner lookup has no `if Mix.env() == :test` branch",
            mentions?(prod, [:"$ancestors", :ets]) && "the :prod branch walks owners",
            !returns_nil?(prod, :lookup) && "the :prod lookup/0 is not nil"
          ]
          |> Enum.filter(& &1)
          |> Enum.map(&%{file: file, line: nil, message: &1})

        own ++
          for rel <- files(root, lib),
              rel != file,
              {outside, _inside} = branches(File.read!(Path.join(root, rel))),
              mentions?(outside, [{name, :lookup} | List.wrap(owner[:key])]),
              do: %{file: rel, line: nil, message: "reads the owner outside `Mix.env() == :test`"}

      {:error, _} ->
        [%{file: file, line: nil, message: "no owner lookup"}]
    end
  end

  defp branches(source) do
    source
    |> Code.string_to_quoted!()
    |> Macro.prewalk([], fn
      {:if, _, [condition, clauses]} = node, inside when is_list(clauses) ->
        if test_env?(condition),
          do: {Keyword.get(clauses, :else), [Keyword.get(clauses, :do) | inside]},
          else: {node, inside}

      node, inside ->
        {node, inside}
    end)
  end

  defp test_env?({:==, _, [{{:., _, [{:__aliases__, _, [:Mix]}, :env]}, _, []}, :test]}), do: true
  defp test_env?({:and, _, [left, _right]}), do: test_env?(left)
  defp test_env?(_condition), do: false

  defp mentions?(ast, needles) do
    {_, found} =
      Macro.prewalk(ast, false, fn
        node, true ->
          {node, true}

        {{:., _, [{:__aliases__, _, aliases}, function]}, _, _} = node, false ->
          {node, {alias_name(List.last(aliases)), function} in needles}

        atom, false when is_atom(atom) ->
          {atom, atom in needles}

        binary, false when is_binary(binary) ->
          {binary, Enum.any?(needles, &(is_atom(&1) and Atom.to_string(&1) == binary))}

        node, false ->
          {node, false}
      end)

    found
  end

  defp alias_name(part) when is_atom(part), do: Atom.to_string(part)
  defp alias_name(_part), do: nil

  defp returns_nil?(ast, name) do
    {_, found} =
      Macro.prewalk(ast, false, fn
        {:def, _, [{^name, _, _}, [do: nil]]} = node, _acc -> {node, true}
        node, acc -> {node, acc}
      end)

    found
  end
end
