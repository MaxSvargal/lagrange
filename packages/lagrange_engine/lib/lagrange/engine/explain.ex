defmodule Lagrange.Engine.Explain do
  @moduledoc """
  Explains a pipeline's roles (`engine/FR-470`): each option a role
  declares, under its concern (`engine/FR-472`), its value, what it makes the engine do and the engine function
  that reads it, with every other place that reads it. `reads/0` finds the
  reads by walking the engine's source for `Pipelines.capability/3`,
  `roles_with/2` and `role_where/3` calls naming an option literally. A read
  in a private function counts for the public functions of its module that
  reach it. Pages live under `docs/reference/pipelines/`.
  """
  @moduledoc tier: :public

  alias Lagrange.Engine.Executors.Model.Info, as: Model
  alias Lagrange.Engine.Pipeline.Dsl.Role
  alias Lagrange.Engine.Pipeline.Info
  alias Lagrange.Engine.Pipelines
  alias Lagrange.Engine.RoleOptions

  @root Path.expand("../../../../..", __DIR__)
  @engine "packages/lagrange_engine/lib/lagrange/engine"
  @pages "docs/reference/pipelines"
  @test_kit ~r{/lib/lagrange/test_kit/}
  @readers %{capability: {2, 3}, roles_with: {1, 2}, role_where: {1, 3}}
  @defs [:def, :defp]

  @type read :: %{
          option: atom(),
          module: module(),
          function: {atom(), arity()} | nil,
          callers: [{atom(), arity()}],
          file: String.t(),
          line: pos_integer()
        }

  @doc "Each shipped pipeline declaring model options, with its page's path; test fixtures and test kits have none."
  @spec pages() :: %{module() => String.t()}
  def pages do
    for module <- Pipelines.declared(),
        shipped?(module),
        Spark.Dsl.Extension.get_entities(module, [:model]) != [],
        into: %{},
        do: {module, Path.join(@pages, "#{Info.pipeline_name(module)}.md")}
  end

  defp shipped?(module) do
    source = to_string(module.module_info(:compile)[:source])
    "lib" in Path.split(source) and not Regex.match?(@test_kit, source)
  end

  @doc "The pipelines whose given page text differs from what `pipeline/1` prints."
  @spec stale(%{module() => String.t()}) :: [module()]
  def stale(pages) do
    for {module, text} <- pages, text != pipeline(module), do: module
  end

  @doc "Writes every page of `pages/0` under the project at `root`."
  @spec write(String.t()) :: [String.t()]
  def write(root) do
    reads = reads()

    for {module, path} <- pages() do
      File.mkdir_p!(Path.join(root, @pages))
      File.write!(Path.join(root, path), pipeline(module, reads))
      path
    end
  end

  @doc "`module`'s roles and the options each declares, as Markdown."
  @spec pipeline(module()) :: String.t()
  def pipeline(module), do: pipeline(module, reads())

  defp pipeline(module, reads) do
    roles = for %Role{retired?: false} = role <- Info.all_roles(module), do: role

    [
      "# Pipeline `#{Info.pipeline_name(module)}`\n\n",
      "The role options `#{inspect(module)}` declares and the engine code that reads ",
      "each (`engine/FR-470`). Written by `mix engine.explain --write`.\n",
      Enum.map(roles, &role(module, &1, reads))
    ]
    |> IO.iodata_to_binary()
  end

  defp role(module, role, reads) do
    declared = declared(module, role)

    body =
      if declared == [],
        do: ["Declares no option; every default applies.\n"],
        else: Enum.map(declared, fn {option, value} -> line(role, option, value, reads) end)

    ["\n## #{role.name}: #{role.label}\n\n", description(role.description), body]
  end

  defp description(""), do: []
  defp description(text), do: [text |> String.split() |> Enum.join(" "), "\n\n"]

  defp declared(module, role) do
    model = Model.role_options(module, role.name)

    for option <- RoleOptions.all(),
        value =
          if(option.concern != :role,
            do: Keyword.fetch!(model, option.name),
            else: Map.fetch!(role, option.name)
          ),
        value != option.default,
        do: {option, value}
  end

  defp line(role, %{reader: nil} = option, _value, _reads) do
    raise ArgumentError,
          "`#{option.concern}.#{RoleOptions.key(option)}` of role `#{role.name}` has no reader: " <>
            "`config :lagrange_engine, :readers` names none for it"
  end

  defp line(_role, option, value, reads) do
    {module, function, arity} = option.reader
    own = Enum.filter(reads, &(&1.option == option.name))

    decides =
      Enum.find(own, &(&1.module == module and &1.function == {function, arity})) ||
        Enum.find(own, &reads?(&1, option.reader))

    others = for read <- own, read != decides, do: "`#{read.file}:#{read.line}`"

    [
      "- `#{option.concern}.#{RoleOptions.key(option)}`: `#{inspect(value)}`. ",
      "#{option.doc} Read by ",
      "`#{inspect(module)}.#{function}/#{arity}`",
      if(decides, do: " (`#{decides.file}:#{decides.line}`)", else: ""),
      if(others == [], do: "", else: "; also read at #{Enum.join(others, ", ")}"),
      ".\n"
    ]
  end

  @doc "Whether `read` is a read by the function `reader`, directly or through a private one."
  @spec reads?(read(), {module(), atom(), arity()}) :: boolean()
  def reads?(read, {module, function, arity}),
    do: read.module == module and {function, arity} in read.callers

  @doc "Every read of a role option in the engine's source, in file and line order."
  @spec reads() :: [read()]
  def reads do
    @root
    |> Path.join(@engine)
    |> Path.join("**/*.ex")
    |> Path.wildcard()
    |> Enum.sort()
    |> Enum.flat_map(&file_reads/1)
  end

  defp file_reads(path) do
    file = Path.relative_to(path, @root)
    ast = path |> File.read!() |> Code.string_to_quoted!(file: path)
    functions = walk(ast, %{module: nil, function: nil}, [])

    functions
    |> Enum.group_by(& &1.module)
    |> Enum.flat_map(fn {_module, defs} -> module_reads(defs, file) end)
    |> Enum.sort_by(& &1.line)
  end

  defp module_reads(defs, file) do
    by_function = Enum.group_by(defs, & &1.function)
    public = for %{kind: :def, function: function} <- defs, uniq: true, do: function

    reaches =
      Map.new(public, fn function -> {function, reach([function], by_function, MapSet.new())} end)

    for %{reads: reads, function: function, module: module} <- defs,
        {option, line} <- reads do
      callers = for {caller, reached} <- reaches, function in reached, do: caller

      %{
        option: option,
        module: module,
        function: function,
        callers: callers,
        file: file,
        line: line
      }
    end
  end

  defp reach([], _by_function, seen), do: seen

  defp reach([function | rest], by_function, seen) do
    if MapSet.member?(seen, function) do
      reach(rest, by_function, seen)
    else
      calls =
        by_function
        |> Map.get(function, [])
        |> Enum.flat_map(& &1.calls)
        |> Enum.filter(&Map.has_key?(by_function, &1))

      reach(calls ++ rest, by_function, MapSet.put(seen, function))
    end
  end

  defp walk({:defmodule, _, [{:__aliases__, _, parts}, [do: body]]}, context, acc) do
    module = Module.concat(List.wrap(context.module) ++ parts)
    walk(body, %{context | module: module, function: nil}, acc)
  end

  defp walk({kind, _, [head, body]}, %{module: module}, acc)
       when kind in @defs and module != nil do
    function = signature(head)
    {reads, calls} = scan(body, module)
    [%{module: module, kind: kind, function: function, reads: reads, calls: calls} | acc]
  end

  defp walk({left, right}, context, acc), do: walk(right, context, walk(left, context, acc))

  defp walk(list, context, acc) when is_list(list),
    do: Enum.reduce(list, acc, &walk(&1, context, &2))

  defp walk({_, _, args} = node, context, acc) when is_list(args) do
    acc = top_level_reads(node, context, acc)
    walk(args, context, acc)
  end

  defp walk(_ast, _context, acc), do: acc

  defp top_level_reads(node, %{module: module}, acc) when module != nil do
    case read(node, module) do
      nil -> acc
      read -> [%{module: module, kind: :defp, function: nil, reads: [read], calls: []} | acc]
    end
  end

  defp top_level_reads(_node, _context, acc), do: acc

  defp signature({:when, _, [head | _]}), do: signature(head)
  defp signature({name, _, args}) when is_list(args), do: {name, length(args)}
  defp signature({name, _, _}), do: {name, 0}

  defp scan(body, module) do
    {_ast, found} =
      Macro.prewalk(body, {[], []}, fn node, {reads, calls} ->
        reads = if read = read(node, module), do: [read | reads], else: reads
        {node, {reads, local_calls(node) ++ calls}}
      end)

    {reads, calls} = found
    {Enum.reverse(reads), Enum.uniq(calls)}
  end

  defp read({{:., _, [{:__aliases__, _, parts}, name]}, meta, args}, _module)
       when is_list(args),
       do: if(List.last(parts) == :Pipelines, do: option(name, args, meta))

  defp read({name, meta, args}, Pipelines) when is_atom(name) and is_list(args),
    do: option(name, args, meta)

  defp read(_node, _module), do: nil

  defp option(name, args, meta) do
    with {index, arity} <- Map.get(@readers, name),
         index = if(length(args) == arity, do: index, else: index - 1),
         option when is_atom(option) and option != nil <- Enum.at(args, index) do
      {option, meta[:line]}
    else
      _other -> nil
    end
  end

  defp local_calls({:&, _, [{:/, _, [{name, _, _}, arity]}]})
       when is_atom(name) and is_integer(arity),
       do: [{name, arity}]

  defp local_calls({name, _, args}) when is_atom(name) and is_list(args),
    do: [{name, length(args)}, {name, length(args) + 1}]

  defp local_calls(_node), do: []
end
