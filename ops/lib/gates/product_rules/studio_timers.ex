defmodule Ops.Gates.ProductRules.StudioTimers do
  @moduledoc "No studio timer's message writes an assign on a path with no condition on it (`studio/FR-001/S2`, `studio/FR-005/S1`, `testing/FR-026`)."

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules

  @sources [
    "apps/axonn_web/lib/axonn_web/live/studio*.ex",
    "apps/axonn_web/lib/axonn_web/components/studio/**/*.ex"
  ]

  @impl true
  def rules do
    [
      rule("studio_timers", fn root ->
        case files(root, @sources) do
          [] ->
            [
              %{
                file: hd(@sources),
                line: nil,
                message: "the rule found no studio modules to read"
              }
            ]

          paths ->
            for v <- analyze(Enum.map(paths, &{&1, File.read!(Path.join(root, &1))})),
                do: %{
                  file: v.file,
                  line: nil,
                  message:
                    "handle_info(#{inspect(v.tag)}, ...) writes #{inspect(v.writes)} with nothing conditional on it: a re-render on a clock; write the assign only when something changed"
                }
        end
      end)
    ]
  end

  @assign_writers [:assign, :assign_new, :assign_async, :update, :stream, :stream_insert]
  @conditionals [:if, :unless, :case, :cond, :with, :receive, :try]

  @doc "The handlers in `sources` (`{file, source}`) that write an assign for a message they scheduled, unconditionally."
  def analyze(sources) do
    parsed = Enum.map(sources, fn {file, source} -> {file, Code.string_to_quoted!(source)} end)

    scheduled =
      parsed |> Enum.flat_map(fn {_file, ast} -> scheduled_tags(ast) end) |> MapSet.new()

    functions = Enum.reduce(parsed, %{}, fn {_file, ast}, acc -> index_functions(ast, acc) end)

    Enum.flat_map(parsed, fn {file, ast} ->
      ast
      |> handle_info_clauses()
      |> Enum.filter(fn {tag, _body} -> MapSet.member?(scheduled, tag) end)
      |> Enum.reject(fn {_tag, body} -> conditional?(body, functions) end)
      |> Enum.map(fn {tag, body} ->
        %{file: file, tag: tag, writes: assign_writes(body, functions)}
      end)
      |> Enum.reject(&(&1.writes == []))
    end)
  end

  @follow_depth 2

  defp index_functions(ast, acc) do
    ast
    |> collect(fn
      {form, _, [{name, _, args}, [do: body]]}
      when form in [:def, :defp] and is_atom(name) and is_list(args) ->
        {{name, length(args)}, body}

      {form, _, [{:when, _, [{name, _, args} | _]}, [do: body]]}
      when form in [:def, :defp] and is_atom(name) and is_list(args) ->
        {{name, length(args)}, body}

      _other ->
        nil
    end)
    |> Enum.reject(&is_nil/1)
    |> Enum.reduce(acc, fn {key, body}, acc ->
      Map.update(acc, key, [body], &[body | &1])
    end)
  end

  defp callee_bodies(body, functions) do
    body
    |> collect(fn
      {name, _, args} when is_atom(name) and is_list(args) ->
        {name, length(args)}

      {{:., _, [_module, name]}, _, args} when is_atom(name) and is_list(args) ->
        {name, length(args)}

      _other ->
        nil
    end)
    |> Enum.reject(&is_nil/1)
    |> Enum.uniq()
    |> Enum.flat_map(&Map.get(functions, &1, []))
  end

  defp scheduled_tags(ast) do
    ast
    |> collect(fn
      {{:., _, [{:__aliases__, _, [:Process]}, :send_after]}, _, [_dest, message | _rest]} ->
        message_tag(message)

      {{:., _, [{:__aliases__, _, aliases}, :schedule]}, _, [_dest, message | _rest]} ->
        if List.last(aliases) == :Redraw, do: message_tag(message)

      _other ->
        nil
    end)
    |> Enum.reject(&is_nil/1)
  end

  @handlers [:handle_info, :shell_info]

  defp handle_info_clauses(ast) do
    ast
    |> collect(fn
      {kind, _, [{name, _, [pattern | _]}, [do: body]]}
      when kind in [:def, :defp] and name in @handlers ->
        case message_tag(pattern) do
          nil -> nil
          tag -> {tag, body}
        end

      {kind, _, [{:when, _, [{name, _, [pattern | _]} | _]}, [do: body]]}
      when kind in [:def, :defp] and name in @handlers ->
        case message_tag(pattern) do
          nil -> nil
          tag -> {tag, body}
        end

      _other ->
        nil
    end)
    |> Enum.reject(&is_nil/1)
  end

  defp message_tag(tag) when is_atom(tag), do: tag
  defp message_tag({:{}, _, [tag | _]}) when is_atom(tag), do: tag
  defp message_tag({tag, _second}) when is_atom(tag), do: tag
  defp message_tag(_other), do: nil

  defp conditional?(body, functions, depth \\ @follow_depth) do
    direct? =
      body
      |> collect(fn
        {form, _, _args} when form in @conditionals -> form
        _other -> nil
      end)
      |> Enum.any?(&(not is_nil(&1)))

    direct? or
      (depth > 0 and
         Enum.any?(callee_bodies(body, functions), &conditional?(&1, functions, depth - 1)))
  end

  defp assign_writes(body, functions, depth \\ @follow_depth) do
    direct =
      body
      |> collect(fn
        {name, _, args} when name in @assign_writers and is_list(args) -> name
        {{:., _, [_module, name]}, _, args} when name in @assign_writers and is_list(args) -> name
        _other -> nil
      end)
      |> Enum.reject(&is_nil/1)

    followed =
      if depth > 0 do
        Enum.flat_map(callee_bodies(body, functions), &assign_writes(&1, functions, depth - 1))
      else
        []
      end

    Enum.uniq(direct ++ followed)
  end

  defp collect(ast, fun) do
    {_ast, found} =
      Macro.prewalk(ast, [], fn node, acc ->
        case fun.(node) do
          nil -> {node, acc}
          value -> {node, [value | acc]}
        end
      end)

    found
  end
end
