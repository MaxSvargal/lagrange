defmodule Gatehouse.CodeLinks.Unresolved do
  @moduledoc "The places of a compiler record no link can follow (`testing/FR-12205`)."

  @lists [
    {Application, :spec, 1},
    {Application, :spec, 2},
    {:application, :get_key, 2},
    {:code, :all_available, 0},
    {:code, :all_loaded, 0}
  ]

  @evals [
    :compile_file,
    :compile_quoted,
    :compile_string,
    :eval_file,
    :eval_quoted,
    :eval_string,
    :require_file
  ]

  @doc "Each `{path, line, what}` of a record that lists the loaded modules or evaluates what its text does not hold."
  @spec places({Path.t(), map()}, Path.t()) :: [{Path.t(), pos_integer(), String.t()}]
  def places({path, record}, root) do
    found =
      for {from, :call, {module, {name, arity}}, line} <- record.links,
          {module, name, arity} in @lists or (module == Code and name in @evals),
          do: {from, {module, name, arity}, line}

    calls = if found == [], do: [], else: calls(Path.join(root, path))

    for {from, {module, name, arity} = mfa, line} <- found,
        written = for({^line, ^name, args} <- calls, do: args),
        listed?(from, written, &literal?(module, arity, &1)),
        uniq: true,
        do: {path, line, "#{place(from)} calls #{mfa(mfa)}"}
  end

  # What a macro of another file evaluates in a body is no place of this file.
  defp listed?({_module, :body}, [], _literal?), do: false
  defp listed?(_from, [], _literal?), do: true
  defp listed?(_from, written, literal?), do: not Enum.all?(written, literal?)

  defp place({nil, :body}), do: "the file"
  defp place({module, :body}), do: "the body of #{inspect(module)}"
  defp place({module, {name, arity}}), do: mfa({module, name, arity})
  defp mfa({module, name, arity}), do: Exception.format_mfa(module, name, arity)

  defp calls(path) do
    {_, calls} =
      path
      |> File.read!()
      |> Code.string_to_quoted!(emit_warnings: false)
      |> Macro.prewalk([], fn
        {{:., _, [_module, name]}, meta, args} = ast, calls when is_list(args) ->
          {ast, [{meta[:line], name, args} | calls]}

        ast, calls ->
          {ast, calls}
      end)

    calls
  end

  defp literal?(Code, arity, [text | _] = args), do: length(args) == arity and is_binary(text)

  defp literal?(_module, 2, [_ | _] = args),
    do: is_atom(List.last(args)) and List.last(args) != :modules

  defp literal?(_module, _arity, _args), do: false
end
