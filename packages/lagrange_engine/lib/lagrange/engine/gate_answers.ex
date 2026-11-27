defmodule Lagrange.Engine.GateAnswers do
  @moduledoc """
  The literal actions test code answers a gate with, resolved against the
  gates the bound pipeline declares, and the raw `Gates.decide/4` calls in
  test code (`testing/FR-034`). Reads source, never compiled code, because
  the test pipelines compile only under `MIX_ENV=test`.
  """
  @moduledoc tier: :public

  @declaration "Lagrange.Engine.Declaration"
  @sources ["lib/**/*.ex", "dev/**/*.ex", "test/support/**/*.ex"]
  @tests ["test/**/*_test.exs"]
  @test_code [
    "test/**/*.{ex,exs}",
    "dev/test_kit/**/*.ex",
    "test_kit/**/*.ex",
    "lib/lagrange_test_kit.ex",
    "lib/lagrange_test_kit/**/*.ex"
  ]
  @kits [
    "/dev/test_kit/",
    "/test_kit/",
    "/lagrange_test_kit/lib/",
    "/test/support/kit/",
    "/test/support/test_kit/",
    "/lagrange_test_kit_web/test/support/fixture/"
  ]
  @gate_tests [
    "packages/lagrange_engine/test/lagrange/engine/gates_test.exs",
    "packages/lagrange_engine/test/lagrange/engine/scheduling/expiry_and_a_concurrent_decision_still_have_one_winner_test.exs",
    "packages/lagrange_engine/test/lagrange/engine/pause_while_checked_test.exs"
  ]
  @units [:test, :setup, :setup_all, :def, :defp]
  @ref_keys [:route, :pipeline]

  @type gate :: {module :: String.t(), kind :: atom(), actions :: [atom()]}
  @type index :: %{String.t() => %{names: [atom()], gates: [gate()]}}
  @type finding :: %{file: String.t(), line: pos_integer(), detail: String.t()}

  @doc "The pipelines declared in `paths`, each with its names and gates."
  @spec index([Path.t()]) :: index()
  def index(paths) do
    texts = Enum.map(paths, &File.read!/1)
    mixins = texts |> Enum.filter(&String.contains?(&1, "gates do")) |> mixins()
    markers = ["gates do" | Map.keys(mixins)]

    for text <- texts,
        String.contains?(text, markers),
        {module, entry} <- pipelines(text, mixins),
        into: %{},
        do: {module, entry}
  end

  @doc "The index of every pipeline in the projects the `projects` glob names under `root`."
  @spec index_root(Path.t(), String.t()) :: index()
  def index_root(root \\ File.cwd!(), projects \\ "."),
    do: root |> glob(projects, @sources) |> index()

  @doc "The `*_test.exs` files of the projects the `projects` glob names under `root`."
  @spec test_files(Path.t(), String.t()) :: [Path.t()]
  def test_files(root \\ File.cwd!(), projects \\ "."), do: glob(root, projects, @tests)

  @doc """
  Each literal answer in `files` no gate of the bound pipeline declares.
  `index:` defaults to every pipeline under the repository.
  """
  @spec findings([Path.t()], keyword()) :: [finding()]
  def findings(files, opts \\ []) do
    index = Keyword.get_lazy(opts, :index, &index_root/0)

    for file <- files,
        Regex.match?(~r/\banswer\b|\.decide\(/, File.read!(file)),
        {:ok, ast} <- [parse(file)],
        finding <- file_findings(file, ast, Map.merge(index, own(file)), opts),
        do: finding
  end

  @doc "Each `Gates.decide` call in the projects' test code under `root`, its file relative to `root`."
  @spec decide_calls(Path.t(), String.t()) :: [%{file: String.t(), line: pos_integer()}]
  def decide_calls(root \\ File.cwd!(), projects \\ ".") do
    for path <- glob(root, projects, @test_code),
        String.contains?(File.read!(path), ".decide("),
        {:ok, ast} <- [parse(path)],
        line <- decide_lines(ast),
        do: %{file: Path.relative_to(path, root), line: line}
  end

  @doc "Whether a file may call `Gates.decide` directly: the engine's gate tests and the kits."
  @spec decide_allowed?(String.t()) :: boolean()
  def decide_allowed?(file) do
    Enum.any?(@gate_tests, &String.ends_with?(file, &1)) or
      Enum.any?(@kits, &String.contains?("/" <> file, &1))
  end

  @doc """
  The precommit step: `argv` is the changed test files, or empty for every
  test file of the projects the `projects` glob names under `root`. Returns
  the findings as lines, raw `Gates.decide` calls included.
  """
  @spec main([String.t()], Path.t(), String.t()) :: [String.t()]
  def main(argv, root \\ File.cwd!(), projects \\ ".") do
    files =
      if argv == [],
        do: test_files(root, projects),
        else: Enum.map(argv, &Path.expand(&1, root))

    files = Enum.filter(files, &File.exists?/1)
    index = index_root(root, projects)

    answers =
      for finding <- findings(files, index: index),
          do: "  #{Path.relative_to(finding.file, root)}:#{finding.line} #{finding.detail}"

    raw =
      for file <- files,
          relative = Path.relative_to(file, root),
          not decide_allowed?(relative),
          String.contains?(File.read!(file), ".decide("),
          {:ok, ast} <- [parse(file)],
          line <- decide_lines(ast),
          do: "  #{relative}:#{line} calls Gates.decide; answer through the kit's answer/2,3"

    answers ++ raw
  end

  defp glob(root, projects, patterns) do
    patterns
    |> Enum.flat_map(&Path.wildcard(Path.join([root, projects, &1])))
    |> Enum.uniq()
    |> Enum.sort()
  end

  defp parse(path) do
    case Code.string_to_quoted(File.read!(path), columns: false, emit_warnings: false, file: path) do
      {:ok, ast} -> {:ok, ast}
      {:error, _} -> :error
    end
  end

  defp own(file) do
    text = File.read!(file)
    if String.contains?(text, "gates do"), do: Map.new(pipelines(text)), else: %{}
  end

  defp pipelines(text, mixins \\ %{}) do
    case quoted(text) do
      {:ok, ast} -> modules(ast, [], mixins)
      {:error, _} -> []
    end
  end

  defp quoted(text), do: Code.string_to_quoted(text, columns: false, emit_warnings: false)

  defp mixins(texts) do
    for text <- texts,
        {:ok, ast} <- [quoted(text)],
        {name, body} <- module_bodies(ast, []),
        {:defmacro, _, [{:__using__, _, _}, [do: {:quote, _, [[do: block]]}]]} <- children(body),
        gates = gates(block),
        gates != [],
        into: %{},
        do: {name, gates}
  end

  defp module_bodies({:defmodule, _, [{:__aliases__, _, parts}, [do: body]]}, prefix) do
    name = prefix ++ parts
    [{dotted(name), body} | body |> children() |> Enum.flat_map(&module_bodies(&1, name))]
  end

  defp module_bodies({:__block__, _, nodes}, prefix),
    do: Enum.flat_map(nodes, &module_bodies(&1, prefix))

  defp module_bodies(_other, _prefix), do: []

  defp modules({:defmodule, _, [{:__aliases__, _, parts}, [do: body]]}, prefix, mixins) do
    name = prefix ++ parts
    nested = body |> children() |> Enum.flat_map(&modules(&1, name, mixins))

    used =
      for {:use, _, [{:__aliases__, _, used} | _]} <- children(body),
          gate <- Map.get(mixins, dotted(used), []),
          do: gate

    case gates(body) ++ used do
      [] -> nested
      gates -> [{dotted(name), %{names: names(body), gates: gates}} | nested]
    end
  end

  defp modules({:__block__, _, nodes}, prefix, mixins),
    do: Enum.flat_map(nodes, &modules(&1, prefix, mixins))

  defp modules(_other, _prefix, _mixins), do: []

  defp children({:__block__, _, nodes}), do: nodes
  defp children(node), do: [node]

  defp gates(body) do
    body
    |> children()
    |> Enum.flat_map(fn
      {:gates, _, [[do: block]]} ->
        for {:gate, _, [kind, [do: gate]]} <- children(block), is_atom(kind) do
          {kind, for({:action, _, [name | _]} <- children(gate), is_atom(name), do: name)}
        end

      _other ->
        []
    end)
  end

  defp names(body) do
    {_, acc} =
      Macro.prewalk(body, [], fn
        {form, _, [name | _]} = node, acc
        when form in [:pipeline_name, :route] and is_atom(name) ->
          {node, [name | acc]}

        node, acc ->
          {node, acc}
      end)

    Enum.uniq(acc)
  end

  defp file_findings(file, ast, index, _opts) do
    aliases = aliases(ast)
    ast = unpipe(ast)

    case answers(ast, nil, aliases, []) do
      [] -> []
      found -> resolve_answers(found, file, ast, index, aliases)
    end
  end

  defp resolve_answers(found, file, ast, index, aliases) do
    defs = defs(ast)
    source = %{aliases: aliases, defs: defs, graph: graph(defs, aliases)}
    whole = refs(ast, source.aliases)
    setups = ast |> setups() |> Enum.map(&unit_refs(&1, source)) |> merge()

    Enum.flat_map(found, fn {line, action, unit} ->
      unit = unit && unit_refs(unit, source)
      gates = reachable(index, [unit, setups, whole])
      declared = for {_module, _kind, actions} <- gates, action <- actions, uniq: true, do: action

      if action in declared,
        do: [],
        else: [%{file: file, line: line, detail: detail(action, gates)}]
    end)
  end

  defp detail(action, gates) do
    declared =
      Enum.map_join(gates, "; ", fn {module, kind, actions} ->
        "gate #{inspect(kind)} (#{module}) declares #{Enum.map_join(actions, ", ", &inspect/1)}"
      end)

    "answers #{inspect(action)}, which no reachable gate declares: #{declared}. " <>
      "Mark an answer meant to be refused with `refuses: true`"
  end

  defp reachable(index, scopes) do
    modules =
      Enum.find_value(scopes, Map.keys(index) -- [@declaration], fn
        nil -> nil
        refs -> with [] <- bound(index, refs), do: nil
      end)

    for module <- Enum.sort(modules) ++ [@declaration],
        %{gates: gates} <- [Map.get(index, module)],
        {kind, actions} <- gates,
        do: {module, kind, actions}
  end

  defp bound(index, {modules, atoms}) do
    for {module, %{names: names}} <- index,
        module != @declaration,
        module in modules or Enum.any?(names, &(&1 in atoms)),
        do: module
  end

  defp answers({form, _, args} = node, _unit, aliases, acc)
       when form in @units and is_list(args) do
    Enum.reduce(args, acc, &answers(&1, node, aliases, &2))
  end

  defp answers(node, unit, aliases, acc) do
    acc =
      case answer(node, aliases) do
        {line, action} -> [{line, action, unit} | acc]
        nil -> acc
      end

    node |> subnodes() |> Enum.reduce(acc, &answers(&1, unit, aliases, &2))
  end

  defp unit_refs(node, source) do
    names = reach(local_calls(node, source.defs), source.graph, MapSet.new())
    merge([refs(node, source.aliases) | Enum.map(names, &elem(source.graph[&1], 0))])
  end

  defp reach([], _graph, seen), do: MapSet.to_list(seen)

  defp reach([name | rest], graph, seen) do
    if MapSet.member?(seen, name),
      do: reach(rest, graph, seen),
      else: reach(elem(graph[name], 1) ++ rest, graph, MapSet.put(seen, name))
  end

  defp graph(defs, aliases) do
    Map.new(defs, fn {name, body} -> {name, {refs(body, aliases), local_calls(body, defs)}} end)
  end

  defp local_calls(node, defs) do
    {_, acc} =
      Macro.prewalk(node, [], fn
        {form, _, [named]} = node, acc when form in [:setup, :setup_all] ->
          {node, Enum.filter(List.wrap(named), &Map.has_key?(defs, &1)) ++ acc}

        {name, _, args} = node, acc when is_atom(name) and is_list(args) ->
          if Map.has_key?(defs, name), do: {node, [name | acc]}, else: {node, acc}

        node, acc ->
          {node, acc}
      end)

    acc
  end

  defp defs(ast) do
    {_, acc} =
      Macro.prewalk(ast, %{}, fn
        {form, _, [head, body]} = node, acc when form in [:def, :defp] ->
          case name(head) do
            nil -> {node, acc}
            name -> {node, Map.update(acc, name, body, &[&1, body])}
          end

        node, acc ->
          {node, acc}
      end)

    acc
  end

  defp name({:when, _, [head | _]}), do: name(head)
  defp name({name, _, _}) when is_atom(name), do: name
  defp name(_head), do: nil

  defp setups(ast) do
    {_, acc} =
      Macro.prewalk(ast, [], fn
        {form, _, args} = node, acc when form in [:setup, :setup_all] and is_list(args) ->
          {node, [node | acc]}

        node, acc ->
          {node, acc}
      end)

    acc
  end

  defp merge(refs) do
    Enum.reduce(refs, {[], []}, fn {modules, atoms}, {all_modules, all_atoms} ->
      {modules ++ all_modules, atoms ++ all_atoms}
    end)
  end

  defp answer({:answer, meta, [{:__piped__, _, _}, action | rest]}, _aliases),
    do: literal(meta, action, rest)

  defp answer({:answer, meta, [subject, action | rest]}, _aliases) when not is_atom(subject),
    do: literal(meta, action, rest)

  defp answer({{:., _, [{:__aliases__, _, parts}, :answer]}, meta, [_, action | rest]}, aliases) do
    if List.last(resolve(parts, aliases)) == :Test, do: literal(meta, action, rest)
  end

  defp answer({{:., _, [{:__aliases__, _, parts}, :decide]}, meta, [_, action | rest]}, aliases) do
    if List.last(resolve(parts, aliases)) == :Gates, do: literal(meta, action, rest)
  end

  defp answer(_node, _aliases), do: nil

  defp literal(meta, action, rest) when is_atom(action) and action not in [nil, true, false] do
    if refuses?(rest), do: nil, else: {meta[:line], action}
  end

  defp literal(_meta, _action, _rest), do: nil

  defp refuses?(rest) do
    Enum.any?(rest, fn
      opts when is_list(opts) -> Enum.any?(opts, &match?({:refuses, true}, &1))
      _other -> false
    end)
  end

  defp decide_lines(ast) do
    aliases = aliases(ast)

    {_, lines} =
      Macro.prewalk(ast, [], fn
        {{:., _, [{:__aliases__, _, parts}, :decide]}, meta, _} = node, acc ->
          if List.last(resolve(parts, aliases)) == :Gates,
            do: {node, [meta[:line] | acc]},
            else: {node, acc}

        node, acc ->
          {node, acc}
      end)

    Enum.reverse(lines)
  end

  defp unpipe(ast) do
    Macro.prewalk(ast, fn
      {:|>, _, [left, {call, meta, args}]} when is_list(args) ->
        {call, meta, [{:__piped__, [], [left]} | args]}

      node ->
        node
    end)
  end

  defp refs(ast, aliases) do
    {_, acc} =
      Macro.prewalk(ast, {[], []}, fn
        {:__aliases__, _, parts} = node, {modules, atoms} ->
          {node, {[dotted(resolve(parts, aliases)) | modules], atoms}}

        {key, value} = node, {modules, atoms} when key in @ref_keys and is_atom(value) ->
          {node, {modules, [value | atoms]}}

        node, acc ->
          {node, acc}
      end)

    acc
  end

  defp aliases(ast) do
    {_, acc} =
      Macro.prewalk(ast, %{}, fn
        {:alias, _, [{:__aliases__, _, parts}]} = node, acc ->
          {node, Map.put(acc, List.last(parts), parts)}

        {:alias, _, [{:__aliases__, _, parts}, opts]} = node, acc when is_list(opts) ->
          case Keyword.get(opts, :as) do
            {:__aliases__, _, [as]} -> {node, Map.put(acc, as, parts)}
            _ -> {node, Map.put(acc, List.last(parts), parts)}
          end

        {:alias, _, [{{:., _, [{:__aliases__, _, base}, :{}]}, _, leaves}]} = node, acc ->
          {node,
           Enum.reduce(leaves, acc, fn
             {:__aliases__, _, parts}, acc -> Map.put(acc, List.last(parts), base ++ parts)
             _other, acc -> acc
           end)}

        node, acc ->
          {node, acc}
      end)

    acc
  end

  defp resolve([head | rest] = parts, aliases) when is_atom(head) do
    case Map.fetch(aliases, head) do
      {:ok, full} -> full ++ rest
      :error -> parts
    end
  end

  defp resolve(parts, _aliases), do: parts

  defp dotted(parts), do: Enum.map_join(parts, ".", &part/1)

  defp part(atom) when is_atom(atom), do: Atom.to_string(atom)
  defp part(_expression), do: "_"

  defp subnodes({left, _, right}) when is_list(right), do: [left | right]
  defp subnodes({left, _, _}), do: [left]
  defp subnodes({left, right}), do: [left, right]
  defp subnodes(list) when is_list(list), do: list
  defp subnodes(_leaf), do: []
end
