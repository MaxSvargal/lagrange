if Mix.env() == :test do
  defmodule Lagrange.Examples.Tautology do
    @moduledoc """
    The tautology lint: an `ensures` check that runs its own action, and an
    example `expect` the subject action computes (`verification/FR-006`).
    Reads source, never modules.
    """
    use Boundary, top_level?: true
    @moduledoc tier: :internal

    alias Lagrange.Examples.Info

    @builders %{
      Ash.Changeset => [:for_create, :for_update, :for_destroy, :for_action],
      Ash.Query => [:for_read, :for_action],
      Ash.ActionInput => [:for_action]
    }

    @type finding :: %{
            kind: :ensures | :expect,
            subject: String.t(),
            example: String.t() | nil,
            check: String.t() | nil,
            call: String.t(),
            line: pos_integer() | nil,
            file: String.t()
          }

    @doc "The findings across `sources`, `[{file, source}]`; an unparsable source is skipped."
    @spec findings([{String.t(), String.t()}]) :: [finding()]
    def findings(sources) do
      modules =
        Enum.flat_map(sources, fn {file, source} ->
          case Code.string_to_quoted(source, file: file, columns: false) do
            {:ok, ast} -> modules(ast, nil, file, aliases(ast))
            {:error, _} -> []
          end
        end)

      functions =
        Enum.reduce(modules, %{}, fn module, acc ->
          Enum.reduce(module.defs, acc, fn {fun, body}, acc ->
            Map.update(acc, {module.name, fun}, [{module, body}], &[{module, body} | &1])
          end)
        end)

      Enum.flat_map(modules, &ensures_findings(&1, functions)) ++
        Enum.flat_map(modules, &expect_findings/1)
    end

    defp ensures_findings(module, functions) do
      for {action, {check_module, fun}} <- module.ensures,
          {owner, body} <- Map.get(functions, {check_module, fun}, []),
          call <- calls(body, module.name, action, owner.aliases) do
        finding(:ensures, {module.name, action}, call, owner.file,
          check: "#{inspect(check_module)}.#{fun}"
        )
      end
    end

    defp expect_findings(%{subject: {resource, action} = subject} = module) do
      for {example, expect} <- module.expects,
          call <- calls(expect, resource, action, module.aliases) do
        finding(:expect, subject, call, module.file, example: Info.key(subject, example))
      end
    end

    defp expect_findings(_module), do: []

    defp finding(kind, subject, {_, meta, _} = call, file, extra) do
      Map.merge(
        %{
          kind: kind,
          subject: Info.key(subject),
          example: nil,
          check: nil,
          call: Macro.to_string(call),
          line: meta[:line],
          file: file
        },
        Map.new(extra)
      )
    end

    defp calls(ast, resource, action, aliases) do
      {_ast, found} =
        ast
        |> unpipe()
        |> Macro.prewalk([], fn
          {{:., _, [{:__aliases__, _, parts}, fun]}, _, args} = node, acc when is_list(args) ->
            if runs?(expand(parts, aliases), fun, args, resource, action, aliases),
              do: {node, [node | acc]},
              else: {node, acc}

          node, acc ->
            {node, acc}
        end)

      Enum.reverse(found)
    end

    defp unpipe(ast) do
      Macro.postwalk(ast, fn
        {:|>, _, [left, right]} -> Macro.pipe(left, right, 0)
        node -> node
      end)
    end

    defp runs?(module, fun, args, resource, action, aliases) do
      cond do
        module == resource ->
          fun in [action, :"#{action}!"]

        fun in Map.get(@builders, module, []) ->
          case args do
            [target, ^action | _] -> target?(target, resource, aliases)
            _ -> false
          end

        true ->
          false
      end
    end

    defp target?({:__aliases__, _, parts}, resource, aliases),
      do: expand(parts, aliases) == resource

    defp target?(_expression, _resource, _aliases), do: true

    defp modules(ast, prefix, file, aliases) do
      ast
      |> exprs()
      |> Enum.flat_map(fn
        {:defmodule, _, [{:__aliases__, _, parts}, [do: body]]} ->
          name = Module.concat(List.wrap(prefix) ++ parts)
          body = exprs(body)
          [module(name, body, file, aliases) | modules(body, name, file, aliases)]

        _ ->
          []
      end)
    end

    defp module(name, body, file, aliases) do
      %{
        name: name,
        file: file,
        aliases: aliases,
        defs: defs(body),
        ensures: ensures(body, aliases),
        subject: subject(body, aliases),
        expects: expects(body)
      }
    end

    defp defs(body) do
      for {kind, _, [head, blocks]} <- body, kind in [:def, :defp], is_list(blocks) do
        {fun_name(head), Keyword.values(blocks)}
      end
    end

    defp fun_name({:when, _, [head | _]}), do: fun_name(head)
    defp fun_name({name, _, _}), do: name

    defp ensures(body, aliases) do
      for {:verification, _, [[do: section]]} <- body,
          {:ensures, _, [action, {{:__aliases__, _, parts}, fun}]} <- exprs(section) do
        {action, {expand(parts, aliases), fun}}
      end
    end

    defp subject(body, aliases) do
      Enum.find_value(body, fn
        {:use, _, [{:__aliases__, _, [:Lagrange, :Examples]}, opts]} when is_list(opts) ->
          case Keyword.get(opts, :for) do
            {{:__aliases__, _, parts}, action} when is_atom(action) ->
              {expand(parts, aliases), action}

            _ ->
              nil
          end

        _ ->
          nil
      end)
    end

    defp expects(body) do
      for {:example, _, [name, [do: block]]} <- body,
          {:expect, _, [expect]} <- exprs(block) do
        {name, expect}
      end
    end

    defp exprs({:__block__, _, exprs}), do: exprs
    defp exprs(nil), do: []
    defp exprs(expr), do: [expr]

    defp aliases(ast) do
      {_ast, aliases} =
        Macro.prewalk(ast, %{}, fn
          {:alias, _, [{:__aliases__, _, parts}]} = node, acc ->
            {node, Map.put(acc, List.last(parts), parts)}

          {:alias, _, [{:__aliases__, _, parts}, [as: {:__aliases__, _, [as]}]]} = node, acc ->
            {node, Map.put(acc, as, parts)}

          node, acc ->
            {node, acc}
        end)

      aliases
    end

    defp expand([head | tail], aliases) when is_atom(head),
      do: Module.concat(Map.get(aliases, head, [head]) ++ tail)

    defp expand(_parts, _aliases), do: nil
  end
end
