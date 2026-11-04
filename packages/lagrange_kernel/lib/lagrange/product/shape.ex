defmodule Lagrange.Product.Shape do
  @moduledoc """
  Each place a product departs from the standard shape with no reason on its
  definition (`platform/FR-093`): the product module's name and path, its
  contexts location, its agent document, its `Repo` options and its
  `Application` children beyond the standard ones. Reads the source, so a
  product that does not compile still gets its findings.
  """
  @moduledoc tier: :internal

  alias Lagrange.Product.Wiring

  @standard_children ["Lagrange.Platform", "Phoenix.PubSub"]

  @doc "The departures of the product at `root` that record no reason."
  @spec findings(Path.t()) :: [Wiring.finding()]
  def findings(root) do
    modules = modules(root)
    recorded = recorded(modules)

    departures =
      product_module(modules) ++
        contexts(root) ++ agent_doc(root) ++ repos(modules) ++ children(modules)

    for {subject, finding} <- departures, subject not in recorded, do: finding
  end

  defp modules(root) do
    for glob <- ["lib/**/*.ex", Path.join(["apps", "*", "lib/**/*.ex"])],
        path <- Path.wildcard(Path.join(root, glob)),
        {:ok, ast} <- [Code.string_to_quoted(File.read!(path))],
        {:defmodule, _, [name, [do: body]]} <- Macro.prewalker(ast) do
      %{path: Path.relative_to(path, root), name: Macro.to_string(name), body: body}
    end
  end

  defp recorded(modules) do
    for module <- modules,
        use_of(module, "Lagrange.Product"),
        {:departure, _, [subject, _reason]} <- Macro.prewalker(module.body),
        into: MapSet.new(),
        do: Macro.to_string(subject)
  end

  defp use_of(%{body: body}, used) do
    Enum.find_value(statements(body), fn
      {:use, meta, [target | options]} ->
        if Macro.to_string(target) == used, do: {meta[:line], List.flatten(options)}

      _statement ->
        nil
    end)
  end

  defp statements({:__block__, _, statements}), do: statements
  defp statements(statement), do: [statement]

  defp product_module(modules) do
    for %{path: path, name: name} = module <- modules,
        {line, _options} <- [use_of(module, "Lagrange.Product")],
        {standard_name, standard_path} = standard(path),
        {name, path} != {standard_name, standard_path} do
      {":product_module",
       {path, line,
        "#{name} at #{path} is the product definition; the standard is #{standard_name} at #{standard_path}"}}
    end
  end

  defp standard(path) do
    {app, lib} =
      case Path.split(path) do
        ["apps", app, "lib" | _] -> {app, Path.join(["apps", app, "lib"])}
        ["lib", entry | _] -> {Path.rootname(entry), "lib"}
      end

    {Macro.camelize(app) <> ".Product", Path.join([lib, app, "product.ex"])}
  end

  defp contexts(root) do
    file = Path.join(root, ".gatehouse.exs")

    with true <- File.exists?(file),
         {:ok, ast} <- file |> File.read!() |> Wiring.parse() do
      for {{:__block__, _, [:contexts]}, {:__block__, meta, [path]}} <- Macro.prewalker(ast),
          is_binary(path),
          path != "contexts.exs" do
        {":contexts",
         {".gatehouse.exs", meta[:line],
          "keeps the contexts at #{path}; the standard is contexts.exs at the root"}}
      end
    else
      _absent -> []
    end
  end

  defp agent_doc(root) do
    file = Path.join(root, "CLAUDE.md")

    if File.exists?(file) and String.trim(File.read!(file)) != "@AGENTS.md",
      do: [
        {":agent_doc",
         {"CLAUDE.md", 1, "holds its own text; the standard is `@AGENTS.md` and the text there"}}
      ],
      else: []
  end

  defp repos(modules) do
    for %{path: path, name: name} = module <- modules,
        {line, options} <- [use_of(module, "Lagrange.Platform.Repo")],
        extra = Keyword.keys(options) -- [:otp_app],
        extra != [] do
      {":repo",
       {path, line, "#{name} passes #{Enum.join(extra, ", ")}; the standard passes otp_app only"}}
    end
  end

  defp children(modules) do
    for %{path: path, name: name, body: body} = module <- modules,
        use_of(module, "Application"),
        scope = scope(body),
        list <- supervised(body),
        element <- entries(list, scope),
        {child, line} <- child(element),
        not standard_child?(child) do
      {child, {path, line, "#{name} starts #{child}, beyond the standard children"}}
    end
  end

  defp scope(body) do
    for node <- Macro.prewalker(body), {key, expression} <- bound(node), into: %{} do
      {key, expression}
    end
  end

  defp bound({:=, _, [{name, _, nil}, expression]}) when is_atom(name),
    do: [{{name, nil}, expression}]

  defp bound({kind, _, [{name, _, args}, [do: expression]]})
       when kind in [:def, :defp] and args in [nil, []],
       do: [{{name, []}, expression}]

  defp bound(_node), do: []

  defp supervised(body) do
    Enum.flat_map(Macro.prewalker(body), fn
      {:|>, _, [list, {{:., _, [{:__aliases__, _, [:Supervisor]}, :start_link]}, _, _}]} -> [list]
      {{:., _, [{:__aliases__, _, [:Supervisor]}, :start_link]}, _, [list, _]} -> [list]
      _node -> []
    end)
  end

  defp entries(list, scope) when is_list(list), do: Enum.flat_map(list, &entry(&1, scope))
  defp entries({:++, _, [left, right]}, scope), do: entries(left, scope) ++ entries(right, scope)
  defp entries({:__block__, _, statements}, scope), do: entries(List.last(statements), scope)

  defp entries({:if, _, [_condition, clauses]}, scope),
    do: Enum.flat_map(Keyword.values(clauses), &entries(&1, scope))

  defp entries({name, _, args}, scope) when is_atom(name) and args in [nil, []] do
    key = {name, args}

    case scope do
      %{^key => expression} -> entries(expression, Map.delete(scope, key))
      _unbound -> []
    end
  end

  defp entries(_expression, _scope), do: []

  defp entry({:|, _, [head, tail]}, scope), do: [head | entries(tail, scope)]
  defp entry(element, _scope), do: [element]

  defp child({:__aliases__, meta, _} = module), do: [{Macro.to_string(module), meta[:line]}]
  defp child({module, _options}), do: child(module)

  defp child({{:., _, [{:__aliases__, _, [:Supervisor]}, :child_spec]}, _, [spec | _]}),
    do: child(spec)

  defp child({wrapper, _, [spec | _]}) when is_atom(wrapper), do: child(spec)
  defp child(_element), do: []

  defp standard_child?(child),
    do: child in @standard_children or String.ends_with?(child, ".Endpoint")
end
