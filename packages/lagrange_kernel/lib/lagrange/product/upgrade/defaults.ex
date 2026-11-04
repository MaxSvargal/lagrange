if Code.ensure_loaded?(Igniter) do
  defmodule Lagrange.Product.Upgrade.Defaults do
    # What the installed packages answer when a product sets nothing (`platform/FR-079`): each
    # package's `.app` env, each extension's `suite/0` rows, and the defaults in code, from
    # `config_keys/0` and from reads in the packages' sources. A place read two ways, or anywhere
    # without a default, has none here, so its row stays.
    @moduledoc false

    alias Lagrange.Extension
    alias Lagrange.Product.Upgrade.ConfigPrune

    @readers [Module.concat(["Application"]), Module.concat(["Lagrange.Config"])]
    @with_default ~w(get_env compile_env moved_env)a
    @without_default ~w(fetch_env! compile_env! fetch_env)a

    @doc "The table `Lagrange.Product.Upgrade.Connection.migrate/2` compares a product's rows with."
    @spec installed(module() | nil) :: ConfigPrune.tables()
    def installed(product \\ nil) do
      apps = for {app, _path} <- Mix.Project.deps_paths(), do: app
      Enum.each(apps, &Application.load/1)
      extensions = contributors(product)

      %{
        shipped:
          for(app <- apps, {key, value} <- shipped(app), into: %{}, do: {{app, key}, value}),
        code: code(extensions),
        suite:
          for(
            extension <- extensions,
            {app, key, value} <- extension |> Extension.get(:suite) |> Keyword.get(:config, []),
            into: %{},
            do: {{app, key}, value}
          )
      }
    end

    defp contributors(product) do
      if product && Code.ensure_loaded?(product) do
        Lagrange.Platform.Application.contributors(product)
      else
        for kind <- [:always, :default],
            extension <- Lagrange.Platform.Config.installed_extensions(kind),
            Code.ensure_loaded?(extension),
            do: extension
      end
    end

    defp shipped(app) do
      with path when is_list(path) <- :code.where_is_file(~c"#{app}.app"),
           {:ok, [{:application, ^app, spec}]} <- :file.consult(path) do
        Keyword.get(spec, :env, [])
      else
        _not_found -> []
      end
    end

    defp code(extensions) do
      sources = for path <- package_sources(), do: File.read!(path)
      known(Enum.flat_map(extensions, &declared/1) ++ Enum.flat_map(sources, &reads/1))
    end

    defp package_sources do
      project =
        with app when not is_nil(app) <- Mix.Project.config()[:app],
             file when not is_nil(file) <- Mix.Project.project_file() do
          [{app, Path.dirname(file)}]
        else
          _no_project -> []
        end

      for {app, root} <- project ++ Map.to_list(Mix.Project.deps_paths()),
          app |> Atom.to_string() |> String.starts_with?("lagrange_"),
          path <- Path.wildcard(Path.join(root, "lib/**/*.ex")),
          do: path
    end

    defp declared(extension) do
      for {app, key, schema} <- Extension.get(extension, :config_keys),
          {option, spec} <- schema,
          Keyword.has_key?(spec, :default) do
        place = if key, do: {app, key, option}, else: {app, option}
        {place, {:default, spec[:default]}}
      end
    end

    defp known(events) do
      for {place, answers} <- Enum.group_by(events, &elem(&1, 0), &elem(&1, 1)),
          [{:default, value}] <- [Enum.uniq(answers)],
          into: %{},
          do: {place, value}
    end

    @spec read_defaults(String.t()) :: %{ConfigPrune.place() => term()}
    def read_defaults(source), do: source |> reads() |> known()

    defp reads(source) do
      case Code.string_to_quoted(source) do
        {:ok, quoted} -> modules(quoted, nil)
        {:error, _unparsable} -> []
      end
    end

    defp modules({:defmodule, _, [{:__aliases__, _, parts}, [{:do, body}]]}, parent) do
      module = Module.concat([parent | parts] |> Enum.reject(&is_nil/1))
      context = %{module: module, aliases: aliases(body), accessors: accessors(body, module)}

      nested =
        for {:defmodule, _, _} = inner <- statements(body),
            event <- modules(inner, module),
            do: event

      own =
        for statement <- statements(body),
            not match?({:defmodule, _, _}, statement),
            do: statement

      nested ++ events(own, context)
    end

    defp modules({:__block__, _, statements}, parent),
      do: Enum.flat_map(statements, &modules(&1, parent))

    defp modules({:if, _, [_condition, [{:do, body} | _]]}, parent), do: modules(body, parent)
    defp modules(_other, _parent), do: []

    defp statements({:__block__, _, statements}), do: statements
    defp statements(single), do: [single]

    defp aliases(body) do
      for {:alias, _, [{:__aliases__, _, parts} | rest]} <- statements(body), into: %{} do
        case rest do
          [[as: {:__aliases__, _, [short]}]] -> {short, parts}
          _plain -> {List.last(parts), parts}
        end
      end
    end

    # `defp config, do: Lagrange.Config.get_env(app, __MODULE__, [])`, and with the key as argument.
    defp accessors(body, module) do
      context = %{module: module, aliases: aliases(body), accessors: %{}}

      for {kind, _, [{name, _, params}, [{:do, read}]]} <- statements(body),
          kind in [:def, :defp],
          is_atom(name),
          reader_call?(read, context),
          into: %{} do
        {{name, length(List.wrap(params))}, {List.wrap(params), read, context}}
      end
    end

    defp reader_call?({{:., _, [{:__aliases__, _, _} = module, _name]}, _, _args}, context),
      do: resolve(module, context) in @readers

    defp reader_call?(_body, _context), do: false

    defp events(nodes, context) do
      {_nodes, events} =
        Macro.prewalk(nodes, [], fn node, events ->
          node = unpipe(node)
          {answered(node), event(node, context) ++ events}
        end)

      events
    end

    # What a `||` already answered is read once, or its option would look read without a default.
    defp answered({:||, meta, [{{:., _, [Access, :get]}, _, [read, _option]}, default]}),
      do: {:||, meta, [read, default]}

    defp answered(node), do: node

    defp unpipe({:|>, _, [left, right]} = node) do
      Macro.pipe(left, right, 0)
    rescue
      ArgumentError -> node
    end

    defp unpipe(node), do: node

    defp event({:||, _, [{{:., _, [Access, :get]}, _, [read, option]}, default]}, context),
      do: option_read(read, option, default_of(default, context), context)

    defp event({{:., _, [Access, :get]}, _, [read, option]}, context),
      do: option_read(read, option, :none, context)

    defp event(
           {{:., _, [{:__aliases__, _, [:Keyword]}, :get]}, _, [read, option, default]},
           context
         ),
         do: option_read(read, option, default_of(default, context), context)

    defp event({{:., _, [{:__aliases__, _, [:Keyword]}, name]}, _, [read, option]}, context)
         when name in [:get, :fetch!, :fetch],
         do: option_read(read, option, :none, context)

    defp event(node, context) do
      case read(node, context) do
        {:ok, {app, [key, option]}, answer} -> [{{app, key, option}, answer}]
        {:ok, {app, key}, answer} -> [{{app, key}, answer}]
        :error -> []
      end
    end

    defp option_read(read, option, answer, context) do
      case {read(unpipe(read), context), term(option, context)} do
        {{:ok, {app, key}, _read_answer}, {:ok, name}} when is_atom(name) and not is_list(key) ->
          [{{app, key, name}, answer}]

        _not_a_read ->
          []
      end
    end

    defp read({{:., _, [{:__aliases__, _, _} = module, name]}, _, [app, key | rest]}, context) do
      with true <- resolve(module, context) in @readers,
           true <- name in @with_default or name in @without_default,
           {:ok, app} when is_atom(app) <- term(app, context),
           {:ok, key} <- term(key, context) do
        answer =
          case rest do
            [default] when name in @with_default -> default_of(default, context)
            _no_default -> :none
          end

        {:ok, {app, key}, answer}
      else
        _other -> :error
      end
    end

    defp read({name, _, args}, %{accessors: accessors} = context) when is_atom(name) do
      arguments = List.wrap(args)

      case Map.fetch(accessors, {name, length(arguments)}) do
        {:ok, {params, read, inner}} ->
          read(unpipe(bind(read, params, arguments)), Map.put(inner, :module, context.module))

        :error ->
          :error
      end
    end

    defp read(_node, _context), do: :error

    defp bind(read, params, arguments) do
      values =
        for {{name, _, _}, value} <- Enum.zip(params, arguments), into: %{}, do: {name, value}

      Macro.postwalk(read, fn
        {name, _, context} = var when is_atom(name) and is_atom(context) ->
          Map.get(values, name, var)

        node ->
          node
      end)
    end

    defp default_of(node, context) do
      case term(node, context) do
        {:ok, value} -> {:default, value}
        :error -> :none
      end
    end

    defp term({:__MODULE__, _, _}, context), do: {:ok, context.module}
    defp term({:__aliases__, _, _} = module, context), do: {:ok, resolve(module, context)}

    defp term(list, context) when is_list(list) do
      list
      |> Enum.map(&term(&1, context))
      |> then(fn terms ->
        if :error in terms, do: :error, else: {:ok, Enum.map(terms, &elem(&1, 1))}
      end)
    end

    defp term({left, right}, context) do
      with {:ok, left} <- term(left, context), {:ok, right} <- term(right, context) do
        {:ok, {left, right}}
      end
    end

    defp term(value, _context) when is_tuple(value), do: :error
    defp term(value, _context), do: {:ok, value}

    defp resolve({:__aliases__, _, [{:__MODULE__, _, _} | rest]}, context),
      do: Module.concat([context.module | rest])

    defp resolve({:__aliases__, _, [head | rest] = parts}, context) do
      if Enum.all?(parts, &is_atom/1),
        do: Module.concat(Map.get(context.aliases, head, [head]) ++ rest),
        else: nil
    end
  end
end
