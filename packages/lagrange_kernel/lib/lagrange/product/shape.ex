defmodule Lagrange.Product.Shape do
  @moduledoc """
  Each place a product departs from the standard shape with no reason on its
  definition (`platform/FR-093`): the product module's name and path, its
  contexts location, its agent document, its `Repo` options and its
  `Application` children beyond the standard ones. A child an installed
  `default:` or `always:` extension contributes is reported with that
  extension, departure or not, unless the section leaves the extension out
  (`platform/FR-322`). Reads the source, so a product that does not compile
  still gets its findings.
  """
  @moduledoc tier: :internal

  alias Lagrange.Product.Wiring

  @standard_children ["Lagrange.Platform", "Phoenix.PubSub"]

  @type contributed :: %{(child :: String.t()) => extension :: String.t()}

  @doc """
  The departures of the product at `root` that record no reason. Options:
  `:contributed`, the children the installed extensions start by their
  extension, read from the loaded applications by default.
  """
  @spec findings(Path.t(), keyword()) :: [Wiring.finding()]
  def findings(root, opts \\ []) do
    modules = modules(root)
    recorded = recorded(modules)
    contributed = Keyword.get_lazy(opts, :contributed, &contributed/0)
    section = section(modules)

    departures =
      product_module(modules) ++
        contexts(root) ++
        agent_doc(root) ++ repos(modules) ++ children(modules, contributed, section)

    for {subject, finding} <- departures, subject not in recorded, do: finding
  end

  @doc "Each child an installed `default:` or `always:` extension starts, by that extension."
  @spec contributed() :: contributed()
  def contributed do
    for kind <- [:default, :always],
        extension <- Lagrange.Platform.Config.installed_extensions(kind),
        module <- Enum.map(extension_children(extension), &module_of/1),
        module != nil,
        into: %{},
        do: {inspect(module), inspect(extension)}
  end

  defp extension_children(extension) do
    List.wrap(Lagrange.Extension.get(extension, :children, [[]]))
  rescue
    _error -> []
  end

  defp module_of({module, _options}) when is_atom(module), do: module
  defp module_of(module) when is_atom(module), do: module
  defp module_of(_spec), do: nil

  defp section(modules) do
    Enum.find_value(modules, :none, fn module ->
      if use_of(module, "Lagrange.Product") do
        Enum.find_value(Macro.prewalker(module.body), fn
          {:extensions, _, [[do: block]]} -> section_of(block)
          _node -> nil
        end)
      end
    end)
  end

  defp section_of(block) do
    nodes = Macro.prewalker(block) |> Enum.to_list()

    %{
      listed: for({:extension, _, [module | _]} <- nodes, do: Macro.to_string(module)),
      left_out:
        for(
          {:leaves_out, _, [modules]} <- nodes,
          module <- List.wrap(modules),
          do: Macro.to_string(module)
        )
    }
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

  defp children(modules, contributed, section) do
    for %{path: path, name: name, body: body} = module <- modules,
        use_of(module, "Application"),
        scope = scope(body),
        list <- supervised(body),
        element <- entries(list, scope),
        {child, line} <- child(element),
        not standard_child?(child) do
      case contributor(child, contributed, section) do
        nil ->
          {child, {path, line, "#{name} starts #{child}, beyond the standard children"}}

        extension ->
          {{:contributed, child},
           {path, line,
            "#{name} starts #{child}, which #{extension} starts when the product lists it; " <>
              listing(extension, section)}}
      end
    end
  end

  defp contributor(child, contributed, section) do
    case Map.fetch(contributed, child) do
      {:ok, extension} -> if left_out?(extension, section), do: nil, else: extension
      :error -> nil
    end
  end

  defp left_out?(_extension, :none), do: false
  defp left_out?(extension, %{left_out: left_out}), do: extension in left_out

  defp listing(_extension, :none),
    do:
      "the product has no extensions section, so it runs and the boot stops on a duplicate start"

  defp listing(extension, %{listed: listed}) do
    if extension in listed,
      do: "the extensions section lists it, so the boot stops on a duplicate start",
      else: "the extensions section does not list it; list it and delete this child"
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
