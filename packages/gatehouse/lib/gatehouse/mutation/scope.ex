defmodule Gatehouse.Mutation.Scope do
  @moduledoc """
  The functions a run mutates (`verification/FR-021`): the `def`/`defp`
  clauses whose lines meet the diff against a base, in a file `sources:`
  matches, or every clause of a named module, file or function.
  """

  @hunk ~r/^@@ -\d+(?:,\d+)? \+(?<start>\d+)(?:,(?<count>\d+))? @@/
  @function ~r{^(?<module>.+)\.(?<name>[^./]+)/(?<arity>\d+)$}

  @type clause :: %{
          file: String.t(),
          module: module(),
          name: atom(),
          arity: non_neg_integer(),
          kind: :def | :defp,
          meta: keyword(),
          node: Macro.t(),
          first: pos_integer(),
          last: pos_integer()
        }

  @doc "The clauses in scope, grouped by file: `[{file, [clause]}]`, sorted."
  def select(root, opts) do
    explicit? = Enum.any?([:module, :file, :function], &Keyword.has_key?(opts, &1))
    named = named(root, opts)

    diffed =
      if not explicit? or Keyword.has_key?(opts, :base),
        do: diffed(root, opts[:base] || Gatehouse.Base.ref(root), source(opts)),
        else: []

    (named ++ diffed)
    |> Enum.uniq_by(&{&1.file, &1.meta})
    |> Enum.group_by(& &1.file)
    |> Enum.sort_by(&elem(&1, 0))
    |> Enum.map(fn {file, clauses} -> {file, Enum.sort_by(clauses, & &1.first)} end)
  end

  @doc "Every function clause in `file`, parsed from the working tree."
  def clauses(root, file), do: root |> Path.join(file) |> File.read!() |> clauses_in(file)

  @doc "Every function clause in `source`, read as `file`; none when it does not parse."
  def clauses_in(source, file) do
    case Code.string_to_quoted(source,
           file: file,
           columns: true,
           token_metadata: true,
           emit_warnings: false
         ) do
      {:ok, ast} -> ast |> walk(nil, []) |> Enum.reverse() |> Enum.map(&Map.put(&1, :file, file))
      {:error, _} -> []
    end
  end

  @doc "The parsed source of `file`, as the mutant prelude compiles it."
  def quoted!(root, file) do
    root
    |> Path.join(file)
    |> File.read!()
    |> Code.string_to_quoted!(
      file: file,
      columns: true,
      token_metadata: true,
      emit_warnings: false
    )
  end

  defp named(root, opts) do
    files = Keyword.get_values(opts, :file)
    modules = opts |> Keyword.get_values(:module) |> Enum.map(&to_module/1)
    functions = opts |> Keyword.get_values(:function) |> Enum.map(&parse_function!/1)

    index =
      if modules == [] and functions == [],
        do: %{},
        else: module_index(root, modules ++ Enum.map(functions, &elem(&1, 0)))

    by_file = Enum.flat_map(files, &clauses(root, &1))

    by_module =
      Enum.flat_map(modules, fn module ->
        index |> Map.get(module, []) |> Enum.flat_map(&clauses(root, &1)) |> in_module(module)
      end)

    by_function =
      Enum.flat_map(functions, fn {module, name, arity} ->
        index
        |> Map.get(module, [])
        |> Enum.flat_map(&clauses(root, &1))
        |> in_module(module)
        |> Enum.filter(&(&1.name == name and &1.arity == arity))
      end)

    by_file ++ by_module ++ by_function
  end

  defp in_module(clauses, module), do: Enum.filter(clauses, &(&1.module == module))

  defp module_index(root, modules) do
    candidates = git_lines(root, ~w(ls-files --cached --others --exclude-standard -- *.ex))

    for file <- candidates,
        File.regular?(Path.join(root, file)),
        source = File.read!(Path.join(root, file)),
        module <- modules,
        String.contains?(source, module |> inspect() |> String.split(".") |> List.last()),
        reduce: %{} do
      acc -> Map.update(acc, module, [file], &Enum.uniq([file | &1]))
    end
  end

  @doc "`\"Mod.fun/2\"` as `{Mod, :fun, 2}`."
  def parse_function!(spec) when is_binary(spec) do
    case Regex.named_captures(@function, spec) do
      %{"module" => m, "name" => n, "arity" => a} ->
        {to_module(m), String.to_atom(n), String.to_integer(a)}

      nil ->
        raise ArgumentError, "expected Mod.fun/arity, got: #{inspect(spec)}"
    end
  end

  defp to_module(module) when is_atom(module), do: module
  defp to_module(module) when is_binary(module), do: Module.concat([module])

  defp source(opts),
    do: Gatehouse.Glob.to_regex(opts[:sources] || Gatehouse.Mutation.default_sources())

  @doc """
  The lines of each file the working tree changes against `base`, `%{file => [line]}`,
  an untracked file mapping to `:all`.
  """
  def changed(root, base) do
    changed =
      root
      |> git_lines(["diff", "--unified=0", "--no-color", "--no-ext-diff", base, "--"])
      |> changed_lines()

    untracked =
      for file <- git_lines(root, ~w(ls-files --others --exclude-standard)),
          into: %{},
          do: {file, :all}

    Map.merge(changed, untracked)
  end

  defp diffed(root, base, source) do
    root
    |> changed(base)
    |> Enum.filter(fn {file, _} ->
      Regex.match?(source, file) and File.regular?(Path.join(root, file))
    end)
    |> Enum.flat_map(fn {file, lines} ->
      root |> clauses(file) |> Enum.filter(&touched?(&1, lines))
    end)
  end

  @doc "Whether `clause` holds one of `lines`, or `:all`."
  def touched?(_clause, :all), do: true

  def touched?(clause, lines),
    do: Enum.any?(lines, &(&1 >= clause.first and &1 <= clause.last))

  defp changed_lines(diff) do
    {acc, _file} =
      Enum.reduce(diff, {%{}, nil}, fn line, {acc, file} ->
        cond do
          String.starts_with?(line, "+++ b/") ->
            {acc, String.replace_prefix(line, "+++ b/", "")}

          String.starts_with?(line, "+++ ") ->
            {acc, nil}

          file != nil and Regex.match?(@hunk, line) ->
            lines = hunk_lines(Regex.named_captures(@hunk, line))
            {Map.update(acc, file, lines, &(&1 ++ lines)), file}

          true ->
            {acc, file}
        end
      end)

    acc
  end

  defp hunk_lines(%{"start" => start, "count" => count}) do
    start = String.to_integer(start)

    case count do
      "" -> [start]
      "0" -> [start, start + 1]
      n -> Enum.to_list(start..(start + String.to_integer(n) - 1))
    end
  end

  defp git_lines(root, args) do
    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, 0} -> String.split(out, "\n", trim: true)
      {out, status} -> raise "git #{Enum.join(args, " ")} exited #{status}: #{out}"
    end
  end

  defp walk({:defmodule, _, [name, [do: body]]}, parent, acc),
    do: walk(body, nest(parent, name), acc)

  defp walk({kind, meta, [head | rest]} = node, module, acc)
       when kind in [:def, :defp] and module != nil and rest != [] do
    case signature(head) do
      {name, arity} ->
        [
          %{
            module: module,
            name: name,
            arity: arity,
            kind: kind,
            meta: meta,
            node: node,
            first: meta[:line],
            last: last_line(node, meta[:line])
          }
          | acc
        ]

      nil ->
        acc
    end
  end

  defp walk({kind, _, _}, _module, acc)
       when kind in [:quote, :defmacro, :defmacrop, :def, :defp, :@],
       do: acc

  defp walk({form, _meta, args}, module, acc) when is_list(args),
    do: Enum.reduce([form | args], acc, &walk(&1, module, &2))

  defp walk({left, right}, module, acc), do: walk(right, module, walk(left, module, acc))

  defp walk(list, module, acc) when is_list(list),
    do: Enum.reduce(list, acc, &walk(&1, module, &2))

  defp walk(_leaf, _module, acc), do: acc

  defp nest(nil, {:__aliases__, _, parts}), do: Module.concat(parts)
  defp nest(parent, {:__aliases__, _, parts}), do: Module.concat([parent | parts])
  defp nest(_parent, name) when is_atom(name), do: name
  defp nest(parent, _other), do: parent

  defp signature({:when, _, [call | _]}), do: signature(call)
  defp signature({name, _, args}) when is_atom(name) and is_list(args), do: {name, length(args)}
  defp signature({name, _, context}) when is_atom(name) and is_atom(context), do: {name, 0}
  defp signature(_), do: nil

  defp last_line(node, first) do
    {_, last} =
      Macro.prewalk(node, first, fn
        {_, meta, _} = n, last when is_list(meta) ->
          lines =
            [
              meta[:line],
              get_in(meta, [:end, :line]),
              get_in(meta, [:closing, :line]),
              get_in(meta, [:end_of_expression, :line])
            ]
            |> Enum.filter(&is_integer/1)

          {n, Enum.max([last | lines])}

        n, last ->
          {n, last}
      end)

    last
  end
end
